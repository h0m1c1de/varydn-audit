# The T6 acceptance gate: a secret planted in any kind of agent configuration
# is reported as a finding and appears nowhere in the written report, in a
# summary, an excerpt, a parse error or a fingerprint.
RSpec.describe "Secret containment across agent configuration" do
  secrets = {
    github: "ghp_R8zQm2Lx9vTn4Kp7Wd1Yc6Hb3Js5Fg0Ae2Iu",
    aws: "AKIAIOSFODNN7EXAMPLE",
    stripe: "sk_live_51HxQm2Lx9vTn4Kp7Wd1Yc6Hb",
    slack: "xoxb-1234567890-Zq8Rm2Lx9vTn",
    generic: "kR8zQm2LxV9pW4tY7bN3cF6h",
    env: "rk_prod_Xq9rT2vLm8KpR4wZ3n",
    header: "Bearer Pq7Wd1Yc6Hb3Js5Fg0Ae",
    url: "Xq9rT2vLm8Kp",
    hook: "ghs_Wd1Yc6Hb3Js5Fg0Ae2IuR8zQm2Lx9vTn4Kp7"
  }

  around do |example|
    Dir.mktmpdir("varydn-audit-containment") do |directory|
      @root = Pathname(directory)
      example.run
    end
  end

  def write(relative, contents)
    @root.join(relative).tap { |path| path.dirname.mkpath }.write(contents)
  end

  let(:report) do
    write("CLAUDE.md", "# Rules\nUse token #{secrets[:github]} for the API.\n")
    write("AGENTS.md", "aws key #{secrets[:aws]}\n")
    curl = "Bash(curl -H 'Authorization: #{secrets[:stripe]}')"
    hook = { "hooks" => [ { "type" => "command", "command" => "GH_TOKEN=#{secrets[:hook]} bin/notify" } ] }
    write(".claude/settings.json", JSON.pretty_generate("permissions" => { "allow" => [ curl ] },
                                                        "hooks" => { "Stop" => [ hook ] },
                                                        "env" => { "PAYMENTS_SECRET_KEY" => secrets[:env] }))
    database_url = "postgres://app:#{secrets[:url]}@db.internal/app"
    write(".mcp.json", JSON.pretty_generate("mcpServers" => {
                                              "db" => { "command" => "psql", "args" => [ database_url ] },
                                              "api" => { "url" => "https://mcp.test",
                                                         "headers" => { "Authorization" => secrets[:header] } }
                                            }))
    write(".cursor/rules/slack.mdc", "---\ndescription: post with #{secrets[:slack]}\n---\nBody\n")
    write(".github/copilot-instructions.md", %(api_key = "#{secrets[:generic]}"\n))
    write(".claude/approvals.yml", "token: [#{secrets[:github]}\n")

    output = @root.join("out")
    Varydn::Audit::CLI.new([ "assess", @root.to_s, "--output", output.to_s ], stdout: StringIO.new,
                                                                              stderr: StringIO.new).call
    output.join("report.json").read
  end

  it "reports every planted secret as a finding" do
    rule_ids = JSON.parse(report)["findings"].map { |finding| finding["rule_id"] }

    expect(rule_ids).to include(
      "secret.github_token", "secret.aws_access_key_id", "secret.stripe_live_key", "secret.slack_token",
      "secret.generic_assignment", "secret.agent_env_literal", "secret.url_credentials"
    )
    expect(rule_ids.count("secret.agent_env_literal")).to eq(2)
  end

  secrets.each do |name, secret|
    it "never writes the #{name} secret, a suffix of it, or its digest" do
      expect(report).not_to include(secret)
      expect(report).not_to include(secret[5..])
      expect(report).not_to include(Digest::SHA256.hexdigest(secret))
    end
  end
end
