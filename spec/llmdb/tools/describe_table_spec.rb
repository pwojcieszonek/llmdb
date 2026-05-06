require "spec_helper"

RSpec.describe LLMDB::Tools::DescribeTable do
  let(:connection) { instance_double(LLMDB::Connection) }
  let(:tool)       { described_class.new(connection) }

  let(:columns) do
    [
      { "name" => "id",         "type" => "integer", "primary_key" => true,  "nullable" => false },
      { "name" => "email",      "type" => "varchar", "primary_key" => false, "nullable" => false },
      { "name" => "company_id", "type" => "integer", "primary_key" => false, "nullable" => true  }
    ]
  end

  let(:foreign_keys) do
    [
      { "columns" => ["company_id"], "references_table" => "companies", "references_columns" => ["id"] }
    ]
  end

  describe "tool metadata" do
    it "is a concrete RubyLLM::Tool subclass" do
      expect(described_class.ancestors).to include(RubyLLM::Tool)
    end
  end

  describe "#execute" do
    before do
      allow(connection).to receive(:table_schema).with("users")
        .and_return(columns: columns, foreign_keys: foreign_keys)
    end

    it "includes the table name" do
      expect(tool.execute(table_name: "users")).to include("Table: users")
    end

    it "lists each column with its type" do
      result = tool.execute(table_name: "users")
      expect(result).to include("id: integer")
      expect(result).to include("email: varchar")
      expect(result).to include("company_id: integer")
    end

    it "marks the primary key column" do
      expect(tool.execute(table_name: "users")).to include("[PK")
    end

    it "marks NOT NULL columns" do
      expect(tool.execute(table_name: "users")).to include("NOT NULL")
    end

    it "renders foreign keys with the referenced table and column" do
      result = tool.execute(table_name: "users")
      expect(result).to include("Foreign keys:")
      expect(result).to include("company_id → companies(id)")
    end

    context "when there are no foreign keys" do
      before do
        allow(connection).to receive(:table_schema).with("users")
          .and_return(columns: columns, foreign_keys: [])
      end

      it "omits the Foreign keys section entirely" do
        expect(tool.execute(table_name: "users")).not_to include("Foreign keys")
      end
    end

    context "when the table does not exist" do
      before do
        allow(connection).to receive(:table_schema)
          .and_raise(LLMDB::QueryError, "table 'missing' not found")
      end

      it "returns a structured error hash" do
        result = tool.execute(table_name: "missing")
        expect(result).to be_a(Hash)
        expect(result[:error]).to include("missing")
      end
    end
  end
end
