RSpec.describe Varydn::Audit::PullRequestReview do
  it "is not evaluated, with the reason, when GitHub was not read" do
    review = described_class.new(Varydn::Audit::Github::Collection.skipped("--no-github was given"))

    expect(review.as_json).to eq("status" => "not_evaluated", "reason" => "--no-github was given")
    expect(review).not_to be_evaluated
  end

  it "is not evaluated when the history could not be read" do
    github = instance_double(Varydn::Audit::Github::Collection,
                             as_json: { "status" => "evaluated",
                                        "merged_pulls" => { "status" => "not_evaluated", "reason" => "403" } })

    expect(described_class.new(github).as_json).to eq("status" => "not_evaluated", "reason" => "403")
  end

  it "lists each merged pull request with its agent involvement" do
    collection, = fixture_collection("merged_pulls_by_date")
    json = described_class.new(collection).as_json

    expect(json["status"]).to eq("evaluated")
    expect(json["pulls"].size).to eq(19)
    expect(json["pulls"].find { |pull| pull["number"] == 59_180 }["agent_involvement"]["status"]).to eq("detected")
  end
end
