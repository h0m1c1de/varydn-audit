RSpec.describe Varydn::Audit::Github::ChangedFile do
  def from_api(filename, patch)
    described_class.from_api("filename" => filename, "status" => "modified", "patch" => patch)
  end

  it "names the gems on the added and removed lines of a lockfile's diff" do
    patch = <<~PATCH
      @@ -80,12 +80,13 @@ GEM
           bcrypt (3.1.20)
      -    devise (4.9.3)
      +    devise (4.9.4)
             orm_adapter (~> 0.1)
      +      warden (~> 1.2.3)
      -    nokogiri (1.16.0-arm64-darwin)
      +    nokogiri (1.16.1-arm64-darwin)
      @@ -300,3 +301,4 @@ DEPENDENCIES
      +  rotp
      +  pundit!
      -  devise (4.9.3) sha256=0123abcd
      +   remote: https://rubygems.org/
      +  specs:
    PATCH

    expect(from_api("Gemfile.lock", patch).changed_gems)
      .to eq(Set["devise", "warden", "nokogiri", "rotp", "pundit"])
  end

  it "reads gems.locked as a lockfile too, in any directory" do
    expect(from_api("engines/billing/gems.locked", "+    stripe (12.0.0)\n").changed_gems).to eq(Set["stripe"])
  end

  it "leaves the gems unknown when GitHub sends no diff" do
    expect(from_api("Gemfile.lock", nil).changed_gems).to be_nil
  end

  it "reads no gems from a file that is not a lockfile" do
    expect(from_api("Gemfile", "+gem \"devise\"\n").changed_gems).to be_nil
  end
end
