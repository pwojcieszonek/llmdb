require "spec_helper"

RSpec.describe LLMDB::Tools::ListTables do
  let(:connection) { instance_double(LLMDB::Connection) }
  let(:tool)       { described_class.new(connection) }

  describe "tool metadata" do
    it "is a concrete RubyLLM::Tool subclass" do
      expect(described_class.ancestors).to include(RubyLLM::Tool)
    end
  end

  describe "#execute" do
    it "returns a comma-joined list of tables" do
      allow(connection).to receive(:tables).and_return(%w[orders products users])
      expect(tool.execute).to eq("orders, products, users")
    end

    it "returns a friendly message when there are no tables" do
      allow(connection).to receive(:tables).and_return([])
      expect(tool.execute).to eq("No tables found in the database.")
    end

    it "returns a structured error hash on QueryError" do
      allow(connection).to receive(:tables).and_raise(LLMDB::QueryError, "permission denied")
      result = tool.execute
      expect(result).to be_a(Hash)
      expect(result[:error]).to include("permission denied")
    end
  end
end
