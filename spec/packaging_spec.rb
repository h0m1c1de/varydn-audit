require "open3"
require "rbconfig"

RSpec.describe "varydn-audit packaging" do
  let(:gem_root) { File.expand_path("..", __dir__) }
  let(:specification) { Gem::Specification.load(File.join(gem_root, "varydn-audit.gemspec")) }

  it "declares no runtime dependencies" do
    expect(specification.runtime_dependencies).to be_empty
  end

  it "ships only library code, the executable, data, the README and the license" do
    allowed = %r{\A(lib/|exe/|data/|README\.md\z|LICENSE\z)}

    expect(specification.files).to all(match(allowed))
    expect(specification.files).to include("exe/varydn-audit", "lib/varydn/audit.rb")
  end

  it "is MIT licensed and carries the license text" do
    expect(specification.license).to eq("MIT")
    expect(specification.files).to include("LICENSE")
  end

  it "requires a Ruby that bundles Prism" do
    expect(specification.required_ruby_version).to eq(Gem::Requirement.new(">= 3.3"))
  end

  describe "the executable" do
    def run_executable(*arguments)
      executable = File.join(gem_root, "exe", "varydn-audit")
      Open3.capture3(RbConfig.ruby, "-I", File.join(gem_root, "lib"), executable, *arguments)
    end

    it "exits with the status the CLI returns" do
      stdout, _stderr, process = run_executable("--version")

      expect(process.exitstatus).to eq(0)
      expect(stdout).to eq("varydn-audit #{Varydn::Audit::VERSION}\n")
    end

    it "reports a missing path on one line with no backtrace" do
      _stdout, stderr, process = run_executable("assess", "/nonexistent/varydn-audit")

      expect(process.exitstatus).to eq(2)
      expect(stderr).to eq("varydn-audit: /nonexistent/varydn-audit does not exist\n")
    end
  end
end
