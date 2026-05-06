module LLMDB
  class Connection
    def initialize(config)
      @config  = config
      @adapter = build_adapter(config)
    end

    def tables
      @adapter.tables
    end

    def table_schema(table_name)
      @adapter.table_schema(table_name)
    end

    def execute(sql)
      @adapter.execute(
        sql,
        permission_mode: @config.permission_mode,
        confirm:         @config.confirm_callback,
        classifier:      @config.write_classifier,
        max_rows:        @config.max_rows
      )
    end


    private

    def build_adapter(config)
      klass = case config.adapter
              when :postgresql then Adapters::Postgresql
              when :mysql      then Adapters::Mysql
              when :oracle     then Adapters::Oracle
              else raise ConfigurationError, "Unknown adapter: #{config.adapter}"
              end
      klass.new(config)
    rescue LoadError => e
      raise ConnectionError, "Missing database driver for #{config.adapter}: #{e.message}"
    end
  end
end
