RSpec.describe Varydn::Audit::PullRequestReview do
  let(:entry) { Varydn::Audit::SensitivePaths::Entry }
  let(:sensitive_paths) do
    instance_double(Varydn::Audit::SensitivePaths, entries: [
                      entry.new(glob: "app/models/patient.rb", category: "sensitive_data", reasons: []),
                      entry.new(glob: "app/policies/**/*", category: "authz", reasons: []),
                      entry.new(glob: "config/credentials/*.yml.enc", category: "crypto", reasons: [])
                    ])
  end

  def review_of(github)
    described_class.new(github, sensitive_paths:)
  end

  it "is not evaluated, with the reason, when GitHub was not read" do
    review = review_of(Varydn::Audit::Github::Collection.skipped("--no-github was given"))

    expect(review.as_json).to eq("status" => "not_evaluated", "reason" => "--no-github was given")
    expect(review).not_to be_evaluated
  end

  it "is not evaluated when the history could not be read" do
    github = instance_double(Varydn::Audit::Github::Collection,
                             as_json: { "status" => "evaluated",
                                        "merged_pulls" => { "status" => "not_evaluated", "reason" => "403" } })

    expect(review_of(github).as_json).to eq("status" => "not_evaluated", "reason" => "403")
  end

  it "lists each merged pull request with its involvement, approvals and sensitive paths" do
    collection, = fixture_collection("merged_pulls_by_date")
    json = review_of(collection).as_json

    expect(json["status"]).to eq("evaluated")
    expect(json["pulls"].size).to eq(19)
    pull = json["pulls"].find { |candidate| candidate["number"] == 59_180 }
    expect(pull["agent_involvement"]["status"]).to eq("detected")
    expect(pull.keys).to include("approvals", "human_approval", "stale_approvals", "sensitive_paths")
  end

  describe "#sensitive_touches" do
    subject(:review) { review_of(Varydn::Audit::Github::Collection.skipped("unused")) }

    def touched(*paths)
      review.sensitive_touches(build_pull(files: paths)).map { |touch| [ touch.path, touch.glob ] }
    end

    it "matches files against each glob as File.fnmatch does, ** included" do
      expect(touched("app/models/patient.rb", "app/policies/admin/user_policy.rb", "app/policies/base.rb",
                     "config/credentials/production.yml.enc", "app/models/patient_test.rb", "lib/app/policies/x.rb"))
        .to eq([ [ "app/models/patient.rb", "app/models/patient.rb" ],
                 [ "app/policies/admin/user_policy.rb", "app/policies/**/*" ],
                 [ "app/policies/base.rb", "app/policies/**/*" ],
                 [ "config/credentials/production.yml.enc", "config/credentials/*.yml.enc" ] ])
    end

    it "agrees with File.fnmatch on every pair" do
      paths = %w[app/policies/a.rb app/policies/deep/er/b.rb app/policiesx/c.rb app/models/patient.rb
                 config/credentials/a/b.yml.enc config/credentials/.hidden.yml.enc]
      flags = File::FNM_PATHNAME | File::FNM_EXTGLOB | File::FNM_DOTMATCH
      expected = paths.product(sensitive_paths.entries).filter_map do |path, sensitive|
        [ path, sensitive.glob ] if File.fnmatch(sensitive.glob, path, flags)
      end

      expect(touched(*paths)).to eq(expected)
    end

    it "counts a sensitive file renamed away" do
      pull = build_pull.with(files: [ Varydn::Audit::Github::ChangedFile.new(
        path: "app/models/person.rb", status: "renamed", previous_path: "app/models/patient.rb"
      ) ])

      expect(review.sensitive_touches(pull).map(&:path)).to eq([ "app/models/patient.rb" ])
    end

    context "with a lockfile on the map for its security gems" do
      let(:sensitive_paths) do
        instance_double(Varydn::Audit::SensitivePaths, entries: [
                          entry.new(glob: "Gemfile.lock", category: "auth", reasons: [], gems: Set["devise", "warden"])
                        ])
      end

      def lockfile_change(patch)
        Varydn::Audit::Github::ChangedFile.from_api("filename" => "Gemfile.lock", "status" => "modified",
                                                    "patch" => patch)
      end

      def touched_by(patch)
        review.sensitive_touches(build_pull.with(files: [ lockfile_change(patch) ])).map(&:path)
      end

      it "ignores a diff that bumps only other gems" do
        expect(touched_by(<<~PATCH)).to be_empty
          @@ -120,7 +120,7 @@ GEM
               rack (>= 2.2.4)
          -    sidekiq (8.1.7)
          +    sidekiq (8.1.8)
               connection_pool (>= 2.3.0)
        PATCH
      end

      it "counts a diff that changes one of the security gems" do
        expect(touched_by(<<~PATCH)).to eq([ "Gemfile.lock" ])
          @@ -80,7 +80,7 @@ GEM
          -    devise (4.9.3)
          +    devise (4.9.4)
               bcrypt (~> 3.0)
        PATCH
      end

      it "counts a security gem added as a dependency of another" do
        expect(touched_by("@@ -1,3 +1,4 @@\n     omniauth (2.1.2)\n+      warden (~> 1.2)\n")).to eq([ "Gemfile.lock" ])
      end

      it "counts a lockfile whose diff GitHub left out" do
        expect(touched_by(nil)).to eq([ "Gemfile.lock" ])
      end
    end

    it "is empty for a pull request touching nothing sensitive" do
      expect(touched("README.md", "app/models/post.rb")).to be_empty
    end
  end
end
