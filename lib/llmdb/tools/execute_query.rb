require "json"

module LLMDB
  module Tools
    class ExecuteQuery < RubyLLM::Tool
      description "Executes a SQL query and returns the results as JSON. " \
                  "SELECT/WITH/EXPLAIN statements always run. " \
                  "INSERT/UPDATE/DELETE/DDL may be blocked or require user " \
                  "confirmation depending on the agent's permission mode."

      params do
        string :sql, description: "A valid SQL statement"
      end

      def initialize(connection)
        super()
        @connection = connection
      end

      def execute(sql:)
        rows = @connection.execute(sql)
        return "Query returned no rows." if rows.empty?

        total  = rows.length
        suffix = total == 1 ? "row" : "rows"
        "#{total} #{suffix}:\n#{JSON.generate(rows)}"
      rescue LLMDB::SafetyError => e
        { error: "Blocked: #{e.message}" }
      rescue LLMDB::QueryError => e
        { error: "Query error: #{e.message}" }
      end
    end
  end
end
