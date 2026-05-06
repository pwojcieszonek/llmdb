require_relative "lib/llmdb/version"

Gem::Specification.new do |spec|
  spec.name    = "llmdb"
  spec.version = LLMDB::VERSION
  spec.authors = ["Piotr Wojcieszonek"]
  spec.email   = ["piotr@wojcieszonek.pl"]

  spec.summary     = "AI-powered database agent using RubyLLM and a local model"
  spec.description = "Interact with PostgreSQL, MySQL, and Oracle databases using natural language. " \
                     "Powered by RubyLLM with a locally-running Ollama model."
  spec.homepage    = "https://github.com/pwojcieszonek/llmdb"
  spec.license     = "MIT"

  spec.required_ruby_version = ">= 3.2"

  spec.metadata = {
    "homepage_uri"          => spec.homepage,
    "source_code_uri"       => spec.homepage,
    "changelog_uri"         => "#{spec.homepage}/blob/main/CHANGELOG.md",
    "bug_tracker_uri"       => "#{spec.homepage}/issues",
    "documentation_uri"     => "#{spec.homepage}/blob/main/README.md",
    "rubygems_mfa_required" => "true",
    "allowed_push_host"     => "https://rubygems.org"
  }

  spec.files = Dir[
    "lib/**/*.rb",
    "llmdb.gemspec",
    "README.md",
    "CHANGELOG.md",
    "LICENSE.txt"
  ]
  spec.require_paths = ["lib"]

  spec.add_dependency "ruby_llm", ">= 1.3"
  spec.add_dependency "sequel",   ">= 5.0"
  spec.add_dependency "zeitwerk", ">= 2.6"

  # In-memory SQLite used only in tests (base adapter specs)
  spec.add_development_dependency "sqlite3",  ">= 2.0"

  # Database adapters — install the one matching your database (not required for tests)
  # gem "pg",       ">= 1.0"   # PostgreSQL
  # gem "mysql2",   ">= 0.5"   # MySQL
  # gem "ruby-oci8", ">= 2.2"  # Oracle (requires Oracle Instant Client)

  spec.add_development_dependency "rspec",   "~> 3.13"
  spec.add_development_dependency "rake",    "~> 13.0"
  spec.add_development_dependency "rubocop", "~> 1.65"
end
