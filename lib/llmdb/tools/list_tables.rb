module LLMDB
  module Tools
    class ListTables < RubyLLM::Tool
      description "Lists all tables available in the database"

      def initialize(connection)
        super()
        @connection = connection
      end

      def execute
        tables = @connection.tables
        return "No tables found in the database." if tables.empty?

        tables.join(", ")
      rescue LLMDB::QueryError => e
        { error: e.message }
      end
    end
  end
end
