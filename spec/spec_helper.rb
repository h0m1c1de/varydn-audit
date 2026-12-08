require "simplecov"

SimpleCov.start do
  enable_coverage :branch
  add_filter "/spec/"
  minimum_coverage line: 90, branch: 75
end

require "varydn/audit"
require "stringio"
require "tmpdir"
require "webmock/rspec"

# No spec reaches the network. GitHub is stubbed through spec/support/github.rb.
WebMock.disable_net_connect!

Dir[File.join(__dir__, "support", "**", "*.rb")].each { |support| require support }

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.disable_monkey_patching!
  config.shared_context_metadata_behavior = :apply_to_host_groups
  config.filter_run_when_matching :focus
  config.example_status_persistence_file_path = "spec/examples.txt"
  config.order = :random
  Kernel.srand config.seed
end
