module LLMDB
  module Adapters
    class Oracle < Base
      # Requires: gem "ruby-oci8" and Oracle Instant Client installed on the system.
      # The :database field should be the Oracle service name or TNS alias.

      def tables
        # Sequel's #tables returns USER_TABLES entries for Oracle — filter out system tables
        @db.tables.map(&:to_s).reject { |t| t.start_with?("SYS_") }.sort
      rescue Sequel::Error => e
        raise QueryError, "Failed to list tables: #{e.message}"
      end

      private

      def connection_params
        {
          adapter:  "oracle",
          host:     @config.host     || "localhost",
          port:     @config.port     || 1521,
          database: @config.database,
          user:     @config.username,
          password: @config.password
        }.compact
      end
    end
  end
end
