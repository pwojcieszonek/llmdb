require "sequel"

module LLMDB
  module Adapters
    class Base
      SAFE_PREFIXES = %w[SELECT WITH EXPLAIN].freeze

      def initialize(config)
        @config = config
        @db = Sequel.connect(connection_params)
      rescue Sequel::DatabaseConnectionError => e
        raise ConnectionError, "Could not connect to #{@config.adapter} database: #{e.message}"
      end

      def tables
        @db.tables.map(&:to_s).sort
      rescue Sequel::Error => e
        raise QueryError, "Failed to list tables: #{e.message}"
      end

      def table_schema(table_name)
        { columns: columns_for(table_name), foreign_keys: foreign_keys_for(table_name) }
      end

      def execute(sql, permission_mode: :read_only, max_rows: 500, confirm: nil, classifier: nil)
        case permission_mode
        when :read_only
          execute_read_only(sql, max_rows)
        when :ask
          execute_with_confirmation(sql, max_rows, confirm, classifier)
        when :full
          fetch_rows(sql, max_rows)
        else
          raise ConfigurationError, "Unknown permission_mode: #{permission_mode.inspect}"
        end
      rescue Sequel::DatabaseError => e
        raise QueryError, "Query failed: #{e.message}"
      rescue Sequel::Error => e
        raise QueryError, "Unexpected error: #{e.message}"
      end

      private

      def columns_for(table_name)
        @db.schema(table_name.to_sym).map do |name, info|
          {
            "name"        => name.to_s,
            "type"        => info[:db_type].to_s,
            "nullable"    => info[:allow_null] != false,
            "primary_key" => info[:primary_key] == true,
            "default"     => info[:ruby_default]
          }
        end
      rescue Sequel::Error => e
        raise QueryError, "Failed to describe table '#{table_name}': #{e.message}"
      end

      def foreign_keys_for(table_name)
        @db.foreign_key_list(table_name.to_sym).map do |fk|
          ref_table = fk[:table].to_s
          ref_cols  = Array(fk[:key]).map(&:to_s)
          # SQLite (and a few other backends) leave :key empty when the FK
          # implicitly references the target's primary key — resolve it here
          # so the LLM always sees a concrete column name.
          ref_cols = primary_key_of(fk[:table]) if ref_cols.empty?

          {
            "columns"            => Array(fk[:columns]).map(&:to_s),
            "references_table"   => ref_table,
            "references_columns" => ref_cols
          }
        end
      rescue Sequel::Error, NotImplementedError
        # Some backends/views don't expose FK metadata — degrade gracefully
        []
      end

      def primary_key_of(table_name)
        @db.schema(table_name.to_sym)
           .select { |_, info| info[:primary_key] }
           .map { |name, _| name.to_s }
      rescue Sequel::Error
        []
      end

      def execute_read_only(sql, max_rows)
        # Fast-fail with a clear message for obvious writes (DROP / DELETE / ...).
        raise SafetyError, blocked_in_read_only_message(sql) if write_query?(sql)
        # Defense-in-depth: even if the token check is bypassed (e.g. a CTE-
        # wrapped DML in PG, a side-effect function, or DDL we forgot to list),
        # the DB engine itself enforces read-only.
        with_read_only_enforcement { fetch_rows(sql, max_rows) }
      end

      def execute_with_confirmation(sql, max_rows, confirm, classifier)
        # Decide whether this query writes by asking a stateless LLM judge
        # (LLMDB::WriteClassifier by default). Unlike the first-token
        # heuristic, the judge inspects the actual semantics of the SQL —
        # it catches CTE-wrapped DML, side-effect functions, etc. Unlike
        # the agent chat that generated the SQL, the judge is fresh, has no
        # task pressure, no tool-result history, and no goal beyond the
        # classification — meaningfully harder to manipulate.
        if classifier_writes?(classifier, sql)
          raise SafetyError, denied_by_user_message(sql) unless confirm&.call(sql)
        end
        fetch_rows(sql, max_rows)
      end

      def classifier_writes?(classifier, sql)
        return true if classifier.nil?

        if classifier.respond_to?(:write?)
          classifier.write?(sql)
        else
          classifier.call(sql)
        end
      end

      def fetch_rows(sql, max_rows)
        rows = @db[sql].all.map { |row| row.transform_keys(&:to_s) }
        rows.first(max_rows)
      end

      # Forces the underlying connection / transaction into a read-only state
      # using the appropriate mechanism for the active backend. The DB engine
      # then rejects any write (DML, DDL, CTE-wrapped DML, side-effect funcs)
      # — this is the layer the user actually relies on for safety.
      def with_read_only_enforcement
        case @db.adapter_scheme
        when :postgres, :mysql, :mysql2, :oracle
          @db.transaction do
            @db.run("SET TRANSACTION READ ONLY")
            yield
          end
        when :sqlite
          # PRAGMA query_only is connection-scoped, so we synchronize on a
          # single connection for both the PRAGMA toggle and the query.
          @db.synchronize do
            @db.run("PRAGMA query_only = ON")
            begin
              yield
            ensure
              @db.run("PRAGMA query_only = OFF")
            end
          end
        else
          # Unknown backend — fall back to token check as the only line of
          # defense. Better to fail loudly so this branch shows up in CI.
          warn "[LLMDB] No DB-level read-only enforcement available for " \
               "adapter_scheme=#{@db.adapter_scheme.inspect} — relying on " \
               "first-token whitelist only."
          yield
        end
      end

      # Best-effort check based on the first SQL token. Used ONLY in :read_only
      # mode for a fast, clear error before hitting the DB. The actual security
      # boundary is #with_read_only_enforcement (DB-level), not this heuristic.
      # In :ask mode the LLM judge (WriteClassifier) decides instead.
      def write_query?(sql)
        first_token = sql.lstrip.split(/\s+/, 2).first.to_s.upcase
        !SAFE_PREFIXES.include?(first_token)
      end

      def blocked_in_read_only_message(sql)
        first_token = sql.lstrip.split(/\s+/, 2).first.to_s.upcase
        "Write queries are blocked in :read_only mode (got: #{first_token}). " \
          "Set permission_mode: :ask or :full to allow non-SELECT statements."
      end

      def denied_by_user_message(sql)
        first_token = sql.lstrip.split(/\s+/, 2).first.to_s.upcase
        "User declined the #{first_token} query."
      end

      def connection_params
        raise NotImplementedError, "#{self.class} must implement #connection_params"
      end
    end
  end
end
