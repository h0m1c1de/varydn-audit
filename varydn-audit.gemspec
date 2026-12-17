require_relative "lib/varydn/audit/version"

Gem::Specification.new do |spec|
  spec.name = "varydn-audit"
  spec.version = Varydn::Audit::VERSION
  spec.authors = [ "Varydn" ]
  spec.summary = "Local evidence report on AI coding agent governance for Rails repositories."
  spec.description = <<~DESCRIPTION
    Inventories AI coding agent configuration, maps sensitive Rails code paths,
    reads GitHub branch protection and merge history with a read-only token, and
    writes an evidence report. Runs entirely on the operator's machine.
  DESCRIPTION
  spec.homepage = "https://varydn.com"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3"

  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir["lib/**/*.rb", "exe/*", "data/**/*", "README.md", "LICENSE"]
  spec.bindir = "exe"
  spec.executables = [ "varydn-audit" ]
  spec.require_paths = [ "lib" ]
end
