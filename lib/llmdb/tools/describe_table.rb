module LLMDB
  module Tools
    class DescribeTable < RubyLLM::Tool
      description "Returns the schema for a given table — columns, types, and " \
                  "foreign-key relationships to other tables"

      params do
        string :table_name, description: "Exact name of the table to describe"
      end

      def initialize(connection)
        super()
        @connection = connection
      end

      def execute(table_name:)
        schema = @connection.table_schema(table_name)

        sections = ["Table: #{table_name}", format_columns(schema[:columns])]
        sections << format_foreign_keys(schema[:foreign_keys]) if schema[:foreign_keys].any?
        sections.join("\n")
      rescue LLMDB::QueryError => e
        { error: e.message }
      end

      private

      def format_columns(columns)
        lines = columns.map do |col|
          flags = []
          flags << "PK"       if col["primary_key"]
          flags << "NOT NULL" unless col["nullable"]
          flag_str = flags.empty? ? "" : "  [#{flags.join(', ')}]"
          "  #{col['name']}: #{col['type']}#{flag_str}"
        end
        "Columns:\n#{lines.join("\n")}"
      end

      def format_foreign_keys(foreign_keys)
        lines = foreign_keys.map do |fk|
          cols     = fk["columns"].join(", ")
          ref_cols = fk["references_columns"].join(", ")
          "  #{cols} → #{fk['references_table']}(#{ref_cols})"
        end
        "Foreign keys:\n#{lines.join("\n")}"
      end
    end
  end
end
