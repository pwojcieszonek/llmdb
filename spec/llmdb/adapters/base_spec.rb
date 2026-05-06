require "spec_helper"

RSpec.describe LLMDB::Adapters::Base do
  # Use a concrete subclass for testing — Base is abstract
  let(:adapter_class) do
    Class.new(described_class) do
      private

      def connection_params
        { adapter: "sqlite", database: ":memory:" }
      end
    end
  end

  let(:config) do
    LLMDB::Configuration.new(
      adapter: :postgresql, database: "test", username: "user",
      llm_provider: :ollama, llm_model: "llama3.2",
      permission_mode: :read_only, max_rows: 10
    )
  end

  let(:adapter) { adapter_class.new(config) }

  describe "#execute" do
    before do
      db = adapter.instance_variable_get(:@db)
      db.create_table(:items) { primary_key :id; String :name }
      db[:items].insert(name: "apple")
      db[:items].insert(name: "banana")
    end

    it "returns rows for a SELECT query" do
      rows = adapter.execute("SELECT * FROM items", permission_mode: :read_only, max_rows: 100)
      expect(rows.length).to eq(2)
      expect(rows.first).to include("name" => "apple")
    end

    it "respects max_rows" do
      rows = adapter.execute("SELECT * FROM items", permission_mode: :read_only, max_rows: 1)
      expect(rows.length).to eq(1)
    end

    it "allows WITH (CTE) queries in :read_only mode" do
      sql = "WITH t AS (SELECT * FROM items) SELECT * FROM t"
      expect { adapter.execute(sql, permission_mode: :read_only, max_rows: 100) }.not_to raise_error
    end

    context "in :read_only mode" do
      it "blocks non-SELECT statements with SafetyError (token check fast-fail)" do
        expect { adapter.execute("DROP TABLE items", permission_mode: :read_only, max_rows: 10) }
          .to raise_error(LLMDB::SafetyError, /:read_only/)
      end

      it "engages DB-level read-only enforcement during query execution" do
        db = adapter.instance_variable_get(:@db)
        # Verify the wrapper actually sets PRAGMA query_only on SQLite
        expect(db).to receive(:run).with("PRAGMA query_only = ON").and_call_original
        expect(db).to receive(:run).with("PRAGMA query_only = OFF").and_call_original

        adapter.execute("SELECT * FROM items", permission_mode: :read_only, max_rows: 10)
      end

      it "rejects writes attempted from inside the read-only wrapper (defense-in-depth)" do
        # If the token check ever lets a write through (e.g. CTE-wrapped DML
        # in a backend that supports it), the DB engine still refuses.
        # We simulate that by attempting a write directly inside the wrapper.
        db = adapter.instance_variable_get(:@db)
        expect {
          adapter.send(:with_read_only_enforcement) do
            db[:items].insert(name: "smuggled")
          end
        }.to raise_error(Sequel::DatabaseError)
      end

      it "issues SET TRANSACTION READ ONLY on PostgreSQL/MySQL/Oracle backends" do
        db = adapter.instance_variable_get(:@db)
        allow(db).to receive(:adapter_scheme).and_return(:postgres)
        allow(db).to receive(:transaction).and_yield
        expect(db).to receive(:run).with("SET TRANSACTION READ ONLY")

        adapter.execute("SELECT * FROM items", permission_mode: :read_only, max_rows: 10)
      end

      it "warns and falls back to token check for unknown adapter schemes" do
        db = adapter.instance_variable_get(:@db)
        allow(db).to receive(:adapter_scheme).and_return(:duckdb_lol)
        expect { adapter.execute("SELECT * FROM items", permission_mode: :read_only, max_rows: 10) }
          .to output(/No DB-level read-only enforcement/).to_stderr
      end
    end

    context "in :ask mode" do
      let(:read_classifier)  { ->(_sql) { false } }
      let(:write_classifier) { ->(_sql) { true } }

      it "does not prompt when the classifier says the query is a read" do
        confirm = double("confirm")
        expect(confirm).not_to receive(:call)

        rows = adapter.execute("SELECT * FROM items",
                               permission_mode: :ask, confirm: confirm,
                               classifier: read_classifier, max_rows: 10)
        expect(rows.length).to eq(2)
      end

      it "executes the query when the classifier says write and confirm returns true" do
        confirm = ->(_sql) { true }
        expect { adapter.execute("DELETE FROM items",
                                 permission_mode: :ask, confirm: confirm,
                                 classifier: write_classifier, max_rows: 10) }.not_to raise_error
      end

      it "raises SafetyError when the classifier says write and confirm returns false" do
        confirm = ->(_sql) { false }
        expect { adapter.execute("DELETE FROM items",
                                 permission_mode: :ask, confirm: confirm,
                                 classifier: write_classifier, max_rows: 10) }
          .to raise_error(LLMDB::SafetyError, /declined/)
      end

      it "raises SafetyError when no confirm callback is supplied (denied by default)" do
        expect { adapter.execute("DELETE FROM items",
                                 permission_mode: :ask, confirm: nil,
                                 classifier: write_classifier, max_rows: 10) }
          .to raise_error(LLMDB::SafetyError, /declined/)
      end

      it "treats a missing classifier as fail-safe (always asks)" do
        confirm = double("confirm")
        expect(confirm).to receive(:call).with(/SELECT/).and_return(true)

        adapter.execute("SELECT * FROM items",
                        permission_mode: :ask, confirm: confirm,
                        classifier: nil, max_rows: 10)
      end

      it "actually persists the write after the user confirms" do
        confirm = ->(_sql) { true }
        adapter.execute("INSERT INTO items VALUES (10, 'new')",
                        permission_mode: :ask, confirm: confirm,
                        classifier: write_classifier, max_rows: 10)

        rows = adapter.execute("SELECT name FROM items WHERE id = 10",
                               permission_mode: :read_only, max_rows: 10)
        expect(rows.first).to include("name" => "new")
      end

      it "accepts a classifier that responds to #write? (e.g. WriteClassifier instance)" do
        classifier = double("classifier")
        expect(classifier).to receive(:write?).with(/INSERT/).and_return(true)

        confirm = ->(_sql) { true }
        adapter.execute("INSERT INTO items VALUES (11, 'instance')",
                        permission_mode: :ask, confirm: confirm,
                        classifier: classifier, max_rows: 10)
      end
    end

    context "in :full mode" do
      it "executes any statement without prompting" do
        expect { adapter.execute("DROP TABLE items", permission_mode: :full, max_rows: 10) }
          .not_to raise_error
      end
    end
  end

  describe "#tables" do
    it "returns table names as strings" do
      db = adapter.instance_variable_get(:@db)
      db.create_table(:widgets) { primary_key :id }
      expect(adapter.tables).to include("widgets")
    end
  end

  describe "#table_schema" do
    before do
      db = adapter.instance_variable_get(:@db)
      db.create_table(:products) do
        primary_key :id
        String :sku, null: false
        Float  :price
      end
      db.create_table(:line_items) do
        primary_key :id
        foreign_key :product_id, :products, null: false
        Integer :quantity
      end
    end

    it "returns a hash with :columns and :foreign_keys keys" do
      schema = adapter.table_schema("products")
      expect(schema).to include(:columns, :foreign_keys)
    end

    it "returns column metadata" do
      columns = adapter.table_schema("products")[:columns]
      names = columns.map { |c| c["name"] }
      expect(names).to include("id", "sku", "price")
    end

    it "marks the primary key column" do
      id_col = adapter.table_schema("products")[:columns].find { |c| c["name"] == "id" }
      expect(id_col["primary_key"]).to be(true)
    end

    it "returns an empty foreign_keys list for a table without FKs" do
      expect(adapter.table_schema("products")[:foreign_keys]).to eq([])
    end

    it "exposes foreign keys with referenced table and columns" do
      fks = adapter.table_schema("line_items")[:foreign_keys]
      expect(fks.length).to eq(1)
      expect(fks.first).to include(
        "columns"            => ["product_id"],
        "references_table"   => "products",
        "references_columns" => ["id"]
      )
    end
  end
end
