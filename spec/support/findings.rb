module FindingHelpers
  def build_finding(**overrides)
    Varydn::Audit::Finding.new(
      rule_id: "agent.config_example",
      category: "agent_configuration",
      severity: "medium",
      title: "Example finding",
      file: "CLAUDE.md",
      line: 3,
      excerpt: "allow everything",
      remediation: "Narrow the permission.",
      **overrides
    )
  end
end

RSpec.configure { |config| config.include FindingHelpers }
