require "spec_helper"

RSpec.describe LLMDB::WriteClassifier do
  let(:config) do
    LLMDB::Configuration.new(
      adapter:      :postgresql,
      database:     "x",
      username:     "u",
      llm_provider: :openai,
      llm_model:    "claude-opus-4-7"
    )
  end

  let(:classifier) { described_class.new(config) }
  let(:chat) do
    instance_double(RubyLLM::Chat,
                    with_instructions: nil,
                    ask: instance_double(RubyLLM::Message, content: response_content))
  end

  before { allow(RubyLLM).to receive(:chat).and_return(chat) }

  describe "#write?" do
    context "when the LLM returns 'write'" do
      let(:response_content) { "write" }

      it "returns true" do
        expect(classifier.write?("DELETE FROM users")).to be(true)
      end
    end

    context "when the LLM returns 'read'" do
      let(:response_content) { "read" }

      it "returns false" do
        expect(classifier.write?("SELECT * FROM users")).to be(false)
      end
    end

    context "when the LLM returns text with surrounding noise" do
      let(:response_content) { "  WRITE.\n" }

      it "still classifies based on the leading word, case-insensitively" do
        expect(classifier.write?("DELETE FROM users")).to be(true)
      end
    end

    context "when the LLM call raises" do
      let(:response_content) { "write" }
      before { allow(chat).to receive(:ask).and_raise(StandardError, "model unreachable") }

      it "fails closed (returns true so the user is prompted)" do
        expect(classifier.write?("SELECT 1")).to be(true)
      end
    end

    context "behaviour of the chat session itself" do
      let(:response_content) { "read" }

      it "spins up a fresh chat per call (no history pollution between SQL statements)" do
        expect(RubyLLM).to receive(:chat).twice.and_return(chat)
        classifier.write?("SELECT 1")
        classifier.write?("SELECT 2")
      end

      it "applies the judge instructions before asking" do
        expect(chat).to receive(:with_instructions).with(described_class::INSTRUCTION).ordered
        expect(chat).to receive(:ask).with(/Classify this SQL/).ordered
        classifier.write?("SELECT 1")
      end

      it "passes assume_model_exists to RubyLLM.chat when configured" do
        config.llm_assume_model_exists = true
        expect(RubyLLM).to receive(:chat).with(hash_including(assume_model_exists: true)).and_return(chat)
        classifier.write?("SELECT 1")
      end
    end
  end

  describe "#call (lambda-compatible alias)" do
    let(:response_content) { "write" }

    it "behaves identically to #write?" do
      expect(classifier.call("UPDATE x SET y = 1")).to eq(classifier.write?("UPDATE x SET y = 1"))
    end
  end
end
