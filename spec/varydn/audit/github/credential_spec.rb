RSpec.describe Varydn::Audit::Github::Credential do
  let(:token) { GithubHelpers::GITHUB_TOKEN }

  describe ".resolve" do
    it "prefers GITHUB_TOKEN and does not ask gh" do
      gh_token = -> { raise "gh should not be asked" }

      credential = described_class.resolve(env: { "GITHUB_TOKEN" => " #{token}\n" }, gh_token:)

      expect(credential.authorization).to eq("Bearer #{token}")
    end

    it "falls back to gh auth token" do
      credential = described_class.resolve(env: { "GITHUB_TOKEN" => "" }, gh_token: -> { "#{token}\n" })

      expect(credential.authorization).to eq("Bearer #{token}")
    end

    it "explains how to provide a token when neither has one" do
      expect { described_class.resolve(env: {}, gh_token: -> {}) }
        .to raise_error(Varydn::Audit::Error, /set GITHUB_TOKEN.*gh auth login/)
    end
  end

  describe ".gh_auth_token" do
    it "reads gh's stdout without putting the token on a command line" do
      status = instance_double(Process::Status, success?: true)
      allow(Open3).to receive(:capture3).with("gh", "auth", "token", "--hostname", "github.com")
                                        .and_return([ "#{token}\n", "", status ])

      expect(described_class.gh_auth_token).to eq("#{token}\n")
    end

    it "answers nil when gh fails or is not installed" do
      failed = instance_double(Process::Status, success?: false)
      allow(Open3).to receive(:capture3).and_return([ "", "not logged in as octocat", failed ])
      expect(described_class.gh_auth_token).to be_nil

      allow(Open3).to receive(:capture3).and_raise(Errno::ENOENT)
      expect(described_class.gh_auth_token).to be_nil
    end
  end

  it "never shows the token when printed or inspected" do
    credential = described_class.new(token)

    [ credential.inspect, credential.to_s, format("%s", credential), [ credential ].inspect ].each do |shown|
      expect(shown).not_to include(token)
    end
  end

  it "scrubs the token from any text" do
    expect(described_class.new(token).scrub("Bearer #{token} and #{token}")).to eq("Bearer [REDACTED] and [REDACTED]")
  end

  it "refuses an empty token" do
    expect { described_class.new("") }.to raise_error(ArgumentError)
  end
end
