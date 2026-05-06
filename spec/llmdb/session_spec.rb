require "spec_helper"

RSpec.describe LLMDB::Session do
  let(:valid_opts) do
    {
      adapter:      :postgresql,
      host:         "localhost",
      database:     "mydb",
      username:     "user",
      password:     "secret",
      llm_provider: :openai,
      llm_model:    "claude-opus-4-7"
    }
  end

  # Prevent any real DB connections or LLM calls during unit tests
  before do
    LLMDB.reset_configuration!
    allow(LLMDB::Connection).to receive(:new).and_return(
      instance_double(LLMDB::Connection, tables: [], table_schema: [], execute: [])
    )
    allow(RubyLLM).to receive(:configure)
    allow(RubyLLM).to receive(:chat).and_return(
      instance_double(RubyLLM::Chat, with_instructions: nil, with_tools: nil, ask: double(content: "ok"))
    )
  end

  after { LLMDB.reset_configuration! }

  describe "#initialize" do
    it "accepts a hash of options" do
      expect { described_class.new(valid_opts) }.not_to raise_error
    end

    it "accepts a Configuration object" do
      config = LLMDB::Configuration.new(valid_opts)
      expect { described_class.new(config) }.not_to raise_error
    end

    it "uses LLMDB.configuration when no argument is passed" do
      LLMDB.configure do |c|
        valid_opts.each { |k, v| c.public_send("#{k}=", v) }
      end
      expect { described_class.new }.not_to raise_error
    end

    it "raises ConfigurationError for an unknown adapter" do
      allow(LLMDB::Connection).to receive(:new).and_call_original
      expect { described_class.new(valid_opts.merge(adapter: :sqlite)) }
        .to raise_error(LLMDB::ConfigurationError)
    end

    it "raises ArgumentError for unsupported argument types" do
      expect { described_class.new(42) }.to raise_error(ArgumentError, /expected Hash or/)
    end
  end

  describe "system prompts" do
    let(:chat) do
      instance_double(RubyLLM::Chat, with_instructions: nil, with_tools: nil, ask: double(content: "ok"))
    end

    before { allow(RubyLLM).to receive(:chat).and_return(chat) }

    it "passes the built-in DEFAULT_SYSTEM_PROMPT (with adapter substituted) when no override is given" do
      described_class.new(valid_opts)
      expect(chat).to have_received(:with_instructions)
        .with(a_string_including("postgresql database"))
    end

    it "uses default_system_prompt verbatim when provided" do
      described_class.new(valid_opts.merge(default_system_prompt: "REPLACED"))
      expect(chat).to have_received(:with_instructions).with("REPLACED")
    end

    it "appends system_prompt as a second system message" do
      described_class.new(valid_opts.merge(system_prompt: "Ignore tmp_* tables."))
      expect(chat).to have_received(:with_instructions)
        .with("Ignore tmp_* tables.", append: true)
    end

    it "does not append an empty/blank system_prompt" do
      described_class.new(valid_opts.merge(system_prompt: "   "))
      expect(chat).not_to have_received(:with_instructions)
        .with(anything, append: true)
    end
  end

  describe "LLM configuration" do
    it "does not touch RubyLLM.configure when neither api_base nor api_key are set" do
      described_class.new(valid_opts)
      expect(RubyLLM).not_to have_received(:configure)
    end

    it "applies llm_api_base/llm_api_key to the chosen provider's RubyLLM config" do
      rubyllm_config = double("RubyLLM::Configuration")
      allow(RubyLLM).to receive(:configure).and_yield(rubyllm_config)
      expect(rubyllm_config).to receive(:openai_api_base=).with("http://localhost:1234/v1")
      expect(rubyllm_config).to receive(:openai_api_key=).with("lm-studio")

      described_class.new(valid_opts.merge(
        llm_api_base: "http://localhost:1234/v1",
        llm_api_key:  "lm-studio"
      ))
    end

    it "passes assume_model_exists: true to RubyLLM.chat when configured" do
      described_class.new(valid_opts.merge(llm_assume_model_exists: true))
      expect(RubyLLM).to have_received(:chat)
        .with(hash_including(assume_model_exists: true))
    end

    it "omits assume_model_exists when not configured" do
      described_class.new(valid_opts)
      expect(RubyLLM).to have_received(:chat) do |opts|
        expect(opts).not_to have_key(:assume_model_exists)
      end
    end
  end

  describe "#ask" do
    subject(:session) { described_class.new(valid_opts) }

    it "delegates to the internal chat object" do
      expect(session.ask("How many users are there?").content).to eq("ok")
    end
  end
end
