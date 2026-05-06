require "spec_helper"

RSpec.describe LLMDB::Tools::ExecuteQuery do
  let(:connection) { instance_double(LLMDB::Connection) }
  let(:tool)       { described_class.new(connection) }

  describe "tool metadata" do
    it "is a concrete RubyLLM::Tool subclass" do
      expect(described_class.ancestors).to include(RubyLLM::Tool)
    end
  end

  describe "#execute" do
    context "when the query returns rows" do
      let(:rows) { [{ "id" => 1, "name" => "Alice" }, { "id" => 2, "name" => "Bob" }] }

      before { allow(connection).to receive(:execute).with("SELECT * FROM users").and_return(rows) }

      it "returns a formatted row count and JSON payload" do
        result = tool.execute(sql: "SELECT * FROM users")
        expect(result).to include("2 rows")
        expect(result).to include("Alice")
      end
    end

    context "when the query returns no rows" do
      before { allow(connection).to receive(:execute).and_return([]) }

      it "returns a human-friendly empty message" do
        result = tool.execute(sql: "SELECT * FROM users WHERE 1=0")
        expect(result).to eq("Query returned no rows.")
      end
    end

    context "when a SafetyError is raised" do
      before do
        allow(connection).to receive(:execute)
          .and_raise(LLMDB::SafetyError, "Only read-only queries are allowed.")
      end

      it "returns a structured error hash with a 'Blocked:' prefix" do
        result = tool.execute(sql: "DROP TABLE users")
        expect(result).to be_a(Hash)
        expect(result[:error]).to start_with("Blocked:")
      end
    end

    context "when a QueryError is raised" do
      before do
        allow(connection).to receive(:execute)
          .and_raise(LLMDB::QueryError, "column 'xyz' does not exist")
      end

      it "returns a structured error hash with a 'Query error:' prefix" do
        result = tool.execute(sql: "SELECT xyz FROM users")
        expect(result).to be_a(Hash)
        expect(result[:error]).to start_with("Query error:")
      end
    end
  end
end
