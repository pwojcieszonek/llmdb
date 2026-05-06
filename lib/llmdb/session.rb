module LLMDB
  class Session
    DEFAULT_SYSTEM_PROMPT = <<~PROMPT
      You are a helpful database assistant connected to a %<adapter>s database.

      You have NO prior knowledge of the database schema. Discover it on demand
      using the available tools:
        - list_tables      — discover which tables exist
        - describe_table   — inspect columns, types, AND foreign-key relationships of a table
        - execute_query    — run a SQL SELECT query and return rows

      Guidelines:
        - Always start by exploring the relevant tables with describe_table when the
          structure is unknown. The schema you discover is remembered for the rest of
          this conversation, so you don't need to re-describe a table you've already seen.
        - When a question involves multiple tables, use describe_table to find foreign-key
          relationships and join correctly — never guess that two columns are related.
        - Explain briefly what query you are running and why.
        - Present results in a clear, human-readable format.
        - If a query may return many rows, add a LIMIT clause.
    PROMPT

    def initialize(config_or_opts = nil)
      @config = resolve_config(config_or_opts)
      @config.validate!
      @connection = Connection.new(@config)
      @chat = build_chat
    end

    def ask(question, &block)
      @chat.ask(question, &block)
    end

    def chat
      @chat
    end

    private

    def resolve_config(input)
      case input
      when Configuration then input
      when Hash          then Configuration.new(input)
      when nil           then LLMDB.configuration
      else
        raise ArgumentError, "expected Hash or LLMDB::Configuration, got #{input.class}"
      end
    end

    def build_chat
      apply_llm_credentials

      chat_opts = { model: @config.llm_model, provider: @config.llm_provider }
      chat_opts[:assume_model_exists] = true if @config.llm_assume_model_exists
      chat = RubyLLM.chat(**chat_opts)

      base_prompt = @config.default_system_prompt ||
                    format(DEFAULT_SYSTEM_PROMPT, adapter: @config.adapter.to_s)
      chat.with_instructions(base_prompt)

      if @config.system_prompt && !@config.system_prompt.to_s.strip.empty?
        chat.with_instructions(@config.system_prompt, append: true)
      end

      chat.with_tools(
        Tools::ListTables.new(@connection),
        Tools::DescribeTable.new(@connection),
        Tools::ExecuteQuery.new(@connection)
      )

      chat
    end

    # Mutates RubyLLM's global config — that's the only way to set the api_base
    # / api_key for a given provider in RubyLLM. Skipped entirely when both are
    # nil so users who configure RubyLLM themselves are left undisturbed.
    def apply_llm_credentials
      return unless @config.llm_api_base || @config.llm_api_key

      provider = @config.llm_provider
      RubyLLM.configure do |c|
        c.public_send("#{provider}_api_base=", @config.llm_api_base) if @config.llm_api_base
        c.public_send("#{provider}_api_key=",  @config.llm_api_key)  if @config.llm_api_key
      end
    end
  end
end
