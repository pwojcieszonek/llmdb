module LLMDB
  class Configuration
    SUPPORTED_ADAPTERS = %i[postgresql mysql oracle].freeze
    PERMISSION_MODES   = %i[read_only ask full].freeze

    # Database connection
    attr_accessor :adapter, :host, :port, :database, :username, :password

    # LLM (provider-agnostic — works with Ollama, LM Studio, OpenAI, Anthropic, Gemini, etc.)
    attr_accessor :llm_provider, :llm_model, :llm_api_base, :llm_api_key,
                  :llm_assume_model_exists

    # Agent behaviour
    # - permission_mode: one of :read_only (default — only SELECT/WITH/EXPLAIN),
    #   :ask (write queries require confirm_callback to return truthy), or
    #   :full (no restrictions). The check is best-effort and based on the
    #   first SQL token; for hard isolation use a read-only DB user.
    # - confirm_callback: a callable taking the SQL string and returning
    #   true/false. Used only when permission_mode == :ask. Defaults to a
    #   built-in TTY prompt; override for non-interactive contexts (web apps,
    #   job queues, etc.).
    # - max_rows: cap on rows returned to the LLM per query.
    # - system_prompt: project-specific context appended on top of the default.
    # - default_system_prompt: replaces the built-in tool/schema-discovery
    #   instructions. Rarely needed.
    attr_accessor :permission_mode, :max_rows, :system_prompt, :default_system_prompt
    attr_writer   :confirm_callback, :write_classifier

    def initialize(opts = {})
      @host     = opts[:host]
      @port     = opts[:port]
      @database = opts[:database]
      @username = opts[:username]
      @password = opts[:password]
      @adapter  = opts[:adapter]&.to_sym

      @llm_provider            = opts[:llm_provider]&.to_sym
      @llm_model               = opts[:llm_model]
      @llm_api_base            = opts[:llm_api_base]
      @llm_api_key             = opts[:llm_api_key]
      @llm_assume_model_exists = opts.fetch(:llm_assume_model_exists, false)

      @permission_mode       = (opts[:permission_mode] || :read_only).to_sym
      @confirm_callback      = opts[:confirm_callback]
      @write_classifier      = opts[:write_classifier]
      @max_rows              = opts[:max_rows] || 500
      @system_prompt         = opts[:system_prompt]
      @default_system_prompt = opts[:default_system_prompt]
    end

    def confirm_callback
      @confirm_callback || self.class.default_confirm_callback
    end

    # Classifier used in :ask mode to decide whether a query writes. Default
    # is an LLM-judge using the same model as the agent. Override with any
    # callable taking a SQL string and returning a boolean for custom logic
    # (e.g. a deterministic SQL parser, a smaller dedicated model, regex).
    def write_classifier
      @write_classifier ||= WriteClassifier.new(self)
    end

    # Default TTY-based confirmation. Returns false when STDIN isn't interactive,
    # which causes the adapter to refuse the write — fail-safe behaviour.
    def self.default_confirm_callback
      lambda do |sql|
        return false unless $stdin.tty?

        $stderr.puts "\n[LLMDB] Pending non-read-only query:"
        sql.each_line { |line| $stderr.puts "  | #{line.chomp}" }
        $stderr.print "[LLMDB] Execute? [y/N] "
        answer = $stdin.gets&.strip&.downcase
        %w[y yes].include?(answer)
      end
    end

    def validate!
      validate_database!
      validate_llm!
      validate_permission_mode!
    end

    private

    def validate_database!
      unless SUPPORTED_ADAPTERS.include?(adapter)
        raise ConfigurationError,
              "adapter must be one of: #{SUPPORTED_ADAPTERS.join(', ')} (got #{adapter.inspect})"
      end

      raise ConfigurationError, ":database is required" if blank?(database)
      raise ConfigurationError, ":username is required" if blank?(username)
    end

    def validate_llm!
      raise ConfigurationError, ":llm_provider is required" if llm_provider.nil?
      raise ConfigurationError, ":llm_model is required"    if blank?(llm_model)
    end

    def validate_permission_mode!
      return if PERMISSION_MODES.include?(permission_mode)

      raise ConfigurationError,
            "permission_mode must be one of: #{PERMISSION_MODES.join(', ')} " \
            "(got #{permission_mode.inspect})"
    end

    def blank?(value)
      value.nil? || value.to_s.strip.empty?
    end
  end
end
