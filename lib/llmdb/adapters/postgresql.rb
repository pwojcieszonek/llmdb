module LLMDB
  module Adapters
    class Postgresql < Base
      private

      def connection_params
        {
          adapter:  "postgres",
          host:     @config.host     || "localhost",
          port:     @config.port     || 5432,
          database: @config.database,
          user:     @config.username,
          password: @config.password
        }.compact
      end
    end
  end
end
