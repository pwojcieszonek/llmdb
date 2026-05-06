require "zeitwerk"
require "ruby_llm"

loader = Zeitwerk::Loader.for_gem
# Treat "LLMDB" as an initialism so the gem's filename `llmdb` resolves to the
# constant `LLMDB` (not Zeitwerk's default `Llmdb`).
loader.inflector.inflect("llmdb" => "LLMDB")
# errors.rb defines multiple constants directly under LLMDB rather than a
# single LLMDB::Errors module, so Zeitwerk can't autoload it by convention.
loader.ignore(File.join(__dir__, "llmdb/errors.rb"))
loader.setup

require_relative "llmdb/errors"

module LLMDB
  class << self
    def configure
      yield(configuration)
    end

    def configuration
      @configuration ||= Configuration.new
    end

    def reset_configuration!
      @configuration = nil
    end
  end
end
