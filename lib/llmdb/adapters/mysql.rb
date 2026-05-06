module LLMDB
  module Adapters
    class Mysql < Base
      private

      def connection_params
        {
          adapter:  "mysql2",
          host:     @config.host     || "localhost",
          port:     @config.port     || 3306,
          database: @config.database,
          user:     @config.username,
          password: @config.password,
          encoding: "utf8mb4"
        }.compact
      end
    end
  end
end
