require "spec_helper"

RSpec.describe LLMDB do
  before { described_class.reset_configuration! }
  after  { described_class.reset_configuration! }

  describe ".configuration" do
    it "returns a memoised Configuration instance" do
      expect(described_class.configuration).to be_a(LLMDB::Configuration)
      expect(described_class.configuration).to equal(described_class.configuration)
    end
  end

  describe ".configure" do
    it "yields the configuration object for in-place mutation" do
      described_class.configure do |c|
        c.adapter  = :postgresql
        c.database = "mydb"
        c.username = "user"
      end

      expect(described_class.configuration.adapter).to  eq(:postgresql)
      expect(described_class.configuration.database).to eq("mydb")
    end
  end

  describe ".reset_configuration!" do
    it "discards the cached configuration so subsequent reads start fresh" do
      described_class.configure { |c| c.adapter = :mysql }
      described_class.reset_configuration!
      expect(described_class.configuration.adapter).to be_nil
    end
  end

  it "does not expose a .new shortcut" do
    expect(described_class).not_to respond_to(:new)
  end
end
