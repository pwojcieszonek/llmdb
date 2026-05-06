require "spec_helper"

RSpec.describe LLMDB::Configuration do
  let(:valid_opts) do
    {
      adapter:      :postgresql,
      host:         "localhost",
      database:     "mydb",
      username:     "user",
      llm_provider: :openai,
      llm_model:    "claude-opus-4-7"
    }
  end

  describe "#initialize" do
    it "sets sensible defaults" do
      config = described_class.new(valid_opts)
      expect(config.permission_mode).to eq(:read_only)
      expect(config.max_rows).to eq(500)
      expect(config.llm_assume_model_exists).to be(false)
    end

    it "normalises permission_mode to a symbol" do
      config = described_class.new(valid_opts.merge(permission_mode: "ask"))
      expect(config.permission_mode).to eq(:ask)
    end

    it "uses a default TTY confirm_callback when none is provided" do
      config = described_class.new(valid_opts)
      expect(config.confirm_callback).to respond_to(:call)
    end

    it "lets the user supply a custom confirm_callback" do
      callback = ->(_sql) { true }
      config   = described_class.new(valid_opts.merge(confirm_callback: callback))
      expect(config.confirm_callback).to be(callback)
    end

    it "lazily builds a default WriteClassifier" do
      config = described_class.new(valid_opts)
      expect(config.write_classifier).to be_a(LLMDB::WriteClassifier)
      # Memoised — same instance on repeat access
      expect(config.write_classifier).to equal(config.write_classifier)
    end

    it "lets the user supply a custom write_classifier" do
      classifier = ->(_sql) { false }
      config     = described_class.new(valid_opts.merge(write_classifier: classifier))
      expect(config.write_classifier).to be(classifier)
    end

    it "accepts LLM overrides" do
      config = described_class.new(valid_opts.merge(
        llm_api_base: "http://localhost:1234/v1",
        llm_api_key:  "lm-studio",
        llm_assume_model_exists: true
      ))
      expect(config.llm_api_base).to eq("http://localhost:1234/v1")
      expect(config.llm_api_key).to  eq("lm-studio")
      expect(config.llm_assume_model_exists).to be(true)
    end

    it "normalises adapter to symbol" do
      config = described_class.new(valid_opts.merge(adapter: "mysql"))
      expect(config.adapter).to eq(:mysql)
    end

    it "normalises llm_provider to symbol" do
      config = described_class.new(valid_opts.merge(llm_provider: "anthropic"))
      expect(config.llm_provider).to eq(:anthropic)
    end

    it "exposes system_prompt and default_system_prompt as nil by default" do
      config = described_class.new(valid_opts)
      expect(config.system_prompt).to         be_nil
      expect(config.default_system_prompt).to be_nil
    end

    it "accepts system_prompt and default_system_prompt overrides" do
      config = described_class.new(valid_opts.merge(
        system_prompt:         "Project glossary: foo means bar",
        default_system_prompt: "Custom base instructions"
      ))
      expect(config.system_prompt).to         eq("Project glossary: foo means bar")
      expect(config.default_system_prompt).to eq("Custom base instructions")
    end
  end

  describe "#validate!" do
    it "passes with valid options" do
      expect { described_class.new(valid_opts).validate! }.not_to raise_error
    end

    it "raises ConfigurationError for unsupported adapter" do
      config = described_class.new(valid_opts.merge(adapter: :sqlite))
      expect { config.validate! }.to raise_error(LLMDB::ConfigurationError, /adapter must be/)
    end

    it "raises ConfigurationError when database is missing" do
      config = described_class.new(valid_opts.merge(database: nil))
      expect { config.validate! }.to raise_error(LLMDB::ConfigurationError, /:database is required/)
    end

    it "raises ConfigurationError when username is missing" do
      config = described_class.new(valid_opts.merge(username: nil))
      expect { config.validate! }.to raise_error(LLMDB::ConfigurationError, /:username is required/)
    end

    it "raises ConfigurationError when llm_provider is missing" do
      config = described_class.new(valid_opts.merge(llm_provider: nil))
      expect { config.validate! }.to raise_error(LLMDB::ConfigurationError, /:llm_provider is required/)
    end

    it "raises ConfigurationError when llm_model is missing" do
      config = described_class.new(valid_opts.merge(llm_model: nil))
      expect { config.validate! }.to raise_error(LLMDB::ConfigurationError, /:llm_model is required/)
    end

    it "raises ConfigurationError for an unsupported permission_mode" do
      config = described_class.new(valid_opts.merge(permission_mode: :godmode))
      expect { config.validate! }.to raise_error(LLMDB::ConfigurationError, /permission_mode must be/)
    end
  end
end
