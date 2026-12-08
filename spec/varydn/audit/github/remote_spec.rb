RSpec.describe Varydn::Audit::Github::Remote do
  describe ".parse" do
    {
      "git@github.com:acme/shop.git" => "acme/shop",
      "git@github.com:acme/shop" => "acme/shop",
      "https://github.com/acme/shop.git" => "acme/shop",
      "https://github.com/acme/shop" => "acme/shop",
      "https://x-access-token@github.com/acme/shop.git" => "acme/shop",
      "ssh://git@github.com/acme/my.app.git" => "acme/my.app",
      "ssh://git@github.com:22/acme/shop.git/" => "acme/shop"
    }.each do |url, slug|
      it "reads #{url}" do
        expect(described_class.parse(url)).to eq(slug)
      end
    end

    [
      "git@gitlab.com:acme/shop.git", "https://github.com.evil.test/acme/shop", "https://github.com/acme",
      "https://github.com/acme/shop/extra", "https://github.com/-acme/shop", "/srv/git/shop.git",
      "https://github.com/acme/.."
    ].each do |url|
      it "does not take #{url} for a GitHub repository" do
        expect(described_class.parse(url)).to be_nil
      end
    end
  end

  describe ".slug" do
    around do |example|
      Dir.mktmpdir("varydn-audit-remote") do |directory|
        @root = Pathname(directory)
        example.run
      end
    end

    def git(*arguments)
      system("git", "-C", @root.to_s, *arguments, exception: true, out: File::NULL, err: File::NULL)
    end

    it "reads the origin remote of a checkout" do
      git("init", "-q")
      git("remote", "add", "origin", "git@github.com:acme/shop.git")

      expect(described_class.slug(@root)).to eq("acme/shop")
    end

    it "is nil without an origin, or outside git" do
      expect(described_class.slug(@root)).to be_nil

      git("init", "-q")
      expect(described_class.slug(@root)).to be_nil
    end

    it "is nil when git is not installed" do
      allow(Open3).to receive(:capture3).and_raise(Errno::ENOENT)

      expect(described_class.slug(@root)).to be_nil
    end
  end
end
