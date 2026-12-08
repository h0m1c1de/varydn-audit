require "json_schemer"

RSpec.describe "assess and GitHub" do
  let(:stdout) { StringIO.new }
  let(:stderr) { StringIO.new }
  let(:schema) { JSONSchemer.schema(Pathname(__dir__).join("../../../../data/report.schema.json").expand_path) }

  around do |example|
    Dir.mktmpdir("varydn-audit-github") do |directory|
      @root = Pathname(directory)
      example.run
    end
  end

  def assess(*arguments, github_client: nil)
    Varydn::Audit::CLI.new([ "assess", @root.to_s, *arguments ], stdout:, stderr:, checks: [], github_client:).call
  end

  def report
    JSON.parse(@root.join("out/report.json").read)
  end

  def replay(name, *arguments, without_github_flag: false)
    fixture = stub_github_fixture(name)
    fixture_flags = fixture_arguments(fixture)
    fixture_flags = fixture_flags.drop(2) if without_github_flag
    assess(*fixture_flags, *arguments, github_client: fixture_client(fixture))
  end

  it "reads the repository named by --github and records it in the report" do
    expect(replay("protected", "--output", @root.join("out").to_s)).to eq(0)

    expect(stdout.string).to include("GitHub acme/clinic: main is protected\n")
    expect(report["github"]).to include("status" => "evaluated", "repository" => "acme/clinic")
    expect(schema.validate(report).map { |error| error["error"] }).to be_empty
  end

  it "says how much could not be read" do
    replay("rulesets_only")

    expect(stdout.string).to include("GitHub rails/rails: main is protected, 3 parts not readable with this token")
  end

  it "says when the plan is why a branch is unprotected" do
    replay("plan_unavailable")

    expect(stdout.string).to include("GitHub h0m1c1de/varydn-audit: main is unprotected " \
                                     "(GitHub's plan for this repository does not enforce protection)")
  end

  it "uses the origin remote when --github is not given" do
    system("git", "-C", @root.to_s, "init", "-q", exception: true)
    system("git", "-C", @root.to_s, "remote", "add", "origin", "https://github.com/h0m1c1de/varydn-cipher-releases",
           exception: true)
    replay("unprotected", without_github_flag: true)

    expect(stdout.string).to include("GitHub h0m1c1de/varydn-cipher-releases: main is unprotected")
  end

  it "warns, and still reports the checkout, when there is no GitHub remote" do
    expect(assess("--output", @root.join("out").to_s)).to eq(0)

    expect(stderr.string).to eq("GitHub not evaluated: origin is not a github.com remote; pass --github OWNER/NAME\n")
    expect(report["github"]).to include("status" => "not_evaluated")
    expect(schema.valid?(report)).to be(true)
  end

  it "reads nothing and says nothing with --no-github" do
    expect(Varydn::Audit::Github::Credential).not_to receive(:resolve)

    assess("--no-github", "--github", "acme/clinic", "--output", @root.join("out").to_s)

    expect(stderr.string).to be_empty
    expect(report["github"]).to eq("status" => "not_evaluated", "reason" => "--no-github was given")
  end

  it "reports a missing token as not evaluated" do
    allow(Varydn::Audit::Github::Credential).to receive(:resolve)
      .and_raise(Varydn::Audit::Github::Error, Varydn::Audit::Github::Credential::MISSING)

    expect(assess("--github", "acme/clinic")).to eq(0)
    expect(stderr.string).to include("GitHub not evaluated: no GitHub token")
  end

  it "reads merged pull requests inside --since and --max-prs" do
    replay("merged_pulls_paginated", "--output", @root.join("out").to_s)

    expect(report["github"]["merged_pulls"]).to include("status" => "evaluated", "count" => 7, "max_pulls" => 7)
    expect(stderr.string).to start_with("Reading mastodon/mastodon from GitHub: branch protection and up to 7 pull " \
                                        "requests merged since ")
    expect(stderr.string).to end_with(". This can take a few minutes.\n")
    expect(schema.validate(report).map { |error| error["error"] }).to be_empty
  end

  it "refuses a --since or --max-prs it cannot use" do
    expect(assess("--since", "last month")).to eq(2)
    expect(stderr.string).to include("varydn-audit: --since takes a number of days or a YYYY-MM-DD date")

    expect(assess("--max-prs", "0")).to eq(2)
    expect(stderr.string).to include("--max-prs must be a whole number of at least 1")
  end

  it "refuses a --github value that is not OWNER/NAME" do
    expect(assess("--github", "https://github.com/acme/clinic")).to eq(2)
    expect(stderr.string).to include("is not OWNER/NAME")
  end

  describe "the response cache" do
    before { allow(Varydn::Audit::Github::Credential).to receive(:resolve).and_return(github_credential) }

    it "lives in the output directory, so a second run makes no requests until --refresh" do
      stub_github_fixture("protected")
      output = @root.join("out").to_s

      assess("--github", "acme/clinic", "--output", output)
      assess("--github", "acme/clinic", "--output", output)
      expect(a_request(:get, github_url("repos/acme/clinic"))).to have_been_made.once

      assess("--github", "acme/clinic", "--output", output, "--refresh")
      expect(a_request(:get, github_url("repos/acme/clinic"))).to have_been_made.twice
      expect(@root.join("out/.varydn-audit/cache").children).not_to be_empty
    end

    it "is not used without --output" do
      stub_github_fixture("protected")

      2.times { assess("--github", "acme/clinic") }

      expect(a_request(:get, github_url("repos/acme/clinic"))).to have_been_made.twice
    end
  end
end
