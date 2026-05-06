module LLMDB
  Error             = Class.new(StandardError)
  ConfigurationError = Class.new(Error)
  ConnectionError   = Class.new(Error)
  SafetyError       = Class.new(Error)
  QueryError        = Class.new(Error)
end
