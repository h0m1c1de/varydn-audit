RSpec.describe Varydn::Audit::Secrets do
  def rule(id)
    described_class::RULES.find { |candidate| candidate.id == id } or raise "unknown rule #{id}"
  end

  def rule_ids(text)
    described_class.scan(text).map { |hit| hit.rule.id }
  end

  it "has unique rule ids" do
    ids = described_class::RULES.map(&:id) + [ described_class::ENV_LITERAL.id ]

    expect(ids.uniq).to eq(ids)
  end

  # Cases ported unchanged from the tests in varydn_cipher/rules.rs.
  describe "parity with varydn_cipher" do
    it "detects an AWS access key id" do
      expect(rule("secret.aws_access_key_id").find(%(AWS_ACCESS_KEY = "AKIAIOSFODNN7EXAMPLE"))).not_to be_nil
    end

    it "ignores a secret read from the environment" do
      generic = rule("secret.generic_assignment")

      expect(generic.find(%(secret_key = ENV["SECRET_KEY_BASE"]))).to be_nil
      expect(generic.find("password: process.env.DB_PASSWORD")).to be_nil
    end

    it "ignores an obvious placeholder" do
      expect(rule("secret.generic_assignment").find(%(api_key = "your_api_key_here"))).to be_nil
    end

    it "catches a high entropy literal secret" do
      expect(rule("secret.generic_assignment").find(%(api_key = "kR8zQm2LxV9pW4tY7bN3cF6h")))
        .to eq("kR8zQm2LxV9pW4tY7bN3cF6h")
    end

    it "separates keys from prose by entropy" do
      expect(described_class.entropy("kR8zQm2LxV9pW4tY7bN3cF6h")).to be > 3.0
      expect(described_class.entropy("the quick brown fox")).to be < 4.0
      expect(described_class.entropy("aaaaaaaaaaaaaaaa")).to be < 1.0
      expect(described_class.entropy("")).to eq(0.0)
    end
  end

  describe "token rules" do
    {
      "secret.github_token" => "ghp_R8zQm2Lx9vTn4Kp7Wd1Yc6Hb3Js5Fg0Ae2Iu",
      "secret.slack_token" => "xoxb-1234567890-abcdefghij",
      "secret.stripe_live_key" => "sk_live_51HxQm2Lx9vTn4Kp7Wd1Yc"
    }.each do |id, token|
      it "detects #{id} and treats the whole token as the secret" do
        expect(rule(id).find("export VALUE=#{token}")).to eq(token)
      end
    end

    it "does not take a Stripe test key for a live one" do
      expect(rule("secret.stripe_live_key").find("sk_test_51HxQm2Lx9vTn4Kp7Wd1Yc")).to be_nil
    end

    it "reports a private key header without marking it for redaction" do
      expect(rule_ids("-----BEGIN OPENSSH PRIVATE KEY-----\n")).to eq([ "secret.private_key_block" ])
      expect(rule("secret.private_key_block").redact).to be(false)
    end
  end

  describe "secret.url_credentials" do
    let(:url_rule) { rule("secret.url_credentials") }

    it "captures the password of a connection string" do
      expect(url_rule.find("postgres://app:Xq9rT2vLm8Kp@db.internal:5432/app")).to eq("Xq9rT2vLm8Kp")
    end

    it "ignores local defaults, environment references and URLs without a password" do
      expect(url_rule.find("postgres://postgres:postgres@localhost/app")).to be_nil
      expect(url_rule.find("postgres://app:${DB_PASSWORD}@db/app")).to be_nil
      expect(url_rule.find("https://user@github.com/acme/app.git")).to be_nil
      expect(url_rule.find("https://example.com:8443/path")).to be_nil
    end
  end

  describe ".scan" do
    it "numbers lines from one and skips suppressed lines" do
      assignment = %(api_key = "kR8zQm2LxV9pW4tY7bN3cF6h")
      text = "harmless\n#{assignment}\n#{assignment} # varydn:ignore\n"

      expect(described_class.scan(text).map(&:line)).to eq([ 2 ])
    end

    it "reports a token once even when the generic rule also matches it" do
      expect(rule_ids(%(token: "ghp_R8zQm2Lx9vTn4Kp7Wd1Yc6Hb3Js5Fg0Ae2Iu"))).to eq([ "secret.github_token" ])
    end

    it "reports the same secret on two lines twice" do
      expect(rule_ids("AKIAIOSFODNN7EXAMPLE\nAKIAIOSFODNN7EXAMPLE\n").size).to eq(2)
    end
  end

  describe ".literals" do
    let(:text) { %({\n  "env": {\n    "STRIPE_SECRET_KEY": "rk_prod_51HxQm2Lx9vTn4Kp7Wd1Yc"\n  }\n}\n) }

    it "flags a high entropy literal under a sensitive key, located by line" do
      hits = described_class.literals([ %w[STRIPE_SECRET_KEY rk_prod_51HxQm2Lx9vTn4Kp7Wd1Yc] ], text)

      expect(hits.map { |hit| [ hit.rule.id, hit.line, hit.sensitive ] })
        .to eq([ [ "secret.agent_env_literal", 3, "rk_prod_51HxQm2Lx9vTn4Kp7Wd1Yc" ] ])
    end

    it "ignores references, placeholders, test keys, short values, non strings and harmless keys" do
      pairs = [
        [ "API_TOKEN", "${API_TOKEN}" ], [ "API_TOKEN", "your_token_here" ], [ "API_KEY", "Ab3$x" ],
        [ "STRIPE_SECRET_KEY", "sk_test_51HxQm2Lx9vTn4Kp7Wd1Yc" ],
        [ "API_KEY", 12_345_678_901 ], [ "LOG_LEVEL", "kR8zQm2LxV9pW4tY7bN3cF6h" ]
      ]

      expect(described_class.literals(pairs, text)).to be_empty
    end

    it "still reports a value it cannot locate, without an excerpt" do
      hit = described_class.literals([ [ "Authorization", "Bearer kR8zQm2LxV9pW4tY7bN3cF6h" ] ], "{}").first

      expect([ hit.line, hit.text ]).to eq([ nil, "" ])
    end
  end

  describe "findings" do
    it "redacts every secret on the line and explains the agent context" do
      line = %(  "args": ["--token", "ghp_R8zQm2Lx9vTn4Kp7Wd1Yc6Hb3Js5Fg0Ae2Iu", "AKIAIOSFODNN7EXAMPLE"]\n)
      hits = described_class.scan(line)
      secrets = hits.map(&:sensitive)

      findings = hits.map { |hit| hit.to_finding(".mcp.json", secrets:) }

      expect(findings.map(&:severity)).to eq(%w[critical critical])
      expect(findings.map(&:excerpt).join).not_to include("R8zQm2Lx", "IOSFODNN")
      expect(findings.first.remediation).to end_with(described_class::AGENT_CONTEXT)
    end
  end
end
