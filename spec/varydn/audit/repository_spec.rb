require "open3"

RSpec.describe Varydn::Audit::Repository do
  around do |example|
    Dir.mktmpdir("varydn-audit-repository") do |directory|
      @workspace = Pathname(directory)
      example.run
    end
  end

  attr_reader :workspace

  let(:root) { workspace.join("acme-health").tap(&:mkpath) }

  def write(relative, contents = "text\n")
    root.join(relative).tap { |path| path.dirname.mkpath }.binwrite(contents)
  end

  def git(*arguments)
    _output, error, status = Open3.capture3("git", "-C", root.to_s, *arguments)
    raise "git #{arguments.join(" ")} failed: #{error}" unless status.success?
  end

  def paths(repository = described_class.new(root))
    repository.files.map(&:path)
  end

  def with_default_external(encoding)
    external = Encoding.default_external
    Encoding.default_external = encoding
    yield
  ensure
    Encoding.default_external = external
  end

  shared_examples "an excluding walker" do
    it "excludes a symlink that resolves outside the root" do
      workspace.join("secrets.txt").write("outside\n")
      root.join("escape.txt").make_symlink(workspace.join("secrets.txt"))
      track("escape.txt")

      repository = described_class.new(root)

      expect(paths(repository)).not_to include("escape.txt")
      expect(repository.skipped["outside_root"]).to eq(1)
    end

    it "keeps a symlink to a file inside the root under the link's own path" do
      write("AGENTS.md", "shared rules\n")
      root.join("CLAUDE.md").make_symlink("AGENTS.md")
      track("AGENTS.md", "CLAUDE.md")

      claude = described_class.new(root).files.find { |file| file.path == "CLAUDE.md" }

      expect(claude.read).to eq("shared rules\n")
    end

    it "excludes binary files" do
      write("public/logo.png", "\x89PNG\r\n\x1A\n\0\0\0\rIHDR".b)
      track("public/logo.png")

      repository = described_class.new(root)

      expect(paths(repository)).to be_empty
      expect(repository.skipped["binary"]).to eq(1)
    end

    it "excludes files over the size cap and keeps files at it" do
      write("db/structure.sql", "a" * 64)
      write("db/huge.sql", "a" * 65)
      track("db/structure.sql", "db/huge.sql")

      repository = described_class.new(root, max_file_bytes: 64)

      expect(paths(repository)).to eq([ "db/structure.sql" ])
      expect(repository.skipped["oversized"]).to eq(1)
    end

    it "keeps the files the Rust scanner skips but this tool reads" do
      %w[db/schema.rb db/structure.sql Gemfile.lock].each { |path| write(path) }
      track("db/schema.rb", "db/structure.sql", "Gemfile.lock")

      expect(paths).to eq(%w[Gemfile.lock db/schema.rb db/structure.sql])
    end

    it "keeps empty files" do
      write("CLAUDE.md", "")
      track("CLAUDE.md")

      expect(paths).to eq([ "CLAUDE.md" ])
    end
  end

  context "with a git work tree" do
    before do
      git("init", "-q")
      write(".gitignore", ".env\n.claude/settings.local.json\nlog/\n")
    end

    def track(*relative)
      git("add", "--force", "--", *relative)
    end

    it_behaves_like "an excluding walker"

    it "lists tracked files only, counting ignored and untracked entries" do
      write("CLAUDE.md")
      write(".claude/settings.json", "{}")
      write(".env", "SECRET=1\n")
      write(".claude/settings.local.json", "{}")
      write("log/development.log")
      write("notes.txt")
      track(".gitignore", "CLAUDE.md", ".claude/settings.json")

      repository = described_class.new(root)

      expect(repository).to be_git
      expect(paths(repository)).to eq([ ".claude/settings.json", ".gitignore", "CLAUDE.md" ])
      expect(repository.skipped.values_at("ignored", "untracked")).to eq([ 3, 1 ])
    end

    it "still sees an ignored file that was committed anyway" do
      write(".claude/settings.local.json", "{}")
      track(".claude/settings.local.json")

      expect(paths).to eq([ ".claude/settings.local.json" ])
    end

    it "excludes tracked files under skipped directories" do
      write("vendor/bundle/gems/rack/lib/rack.rb")
      write("node_modules/react/index.js")
      write("app/models/patient.rb")
      track("vendor", "node_modules", "app")

      repository = described_class.new(root)

      expect(paths(repository)).to eq([ "app/models/patient.rb" ])
      expect(repository.skipped["excluded_directory"]).to eq(2)
    end

    it "counts a tracked file deleted from the work tree as unreadable" do
      write("CLAUDE.md")
      track("CLAUDE.md")
      root.join("CLAUDE.md").delete

      repository = described_class.new(root)

      expect(paths(repository)).to be_empty
      expect(repository.skipped["unreadable"]).to eq(1)
    end

    it "lists paths relative to a root inside a larger checkout" do
      write("apps/web/CLAUDE.md")
      write("README.md")
      track("apps/web/CLAUDE.md", "README.md")

      repository = described_class.new(root.join("apps/web"))

      expect(paths(repository)).to eq([ "CLAUDE.md" ])
    end

    it "keeps non ASCII paths intact" do
      write("docs/réglement.md")
      track("docs/réglement.md")

      expect(paths).to eq([ "docs/réglement.md" ])
      expect(paths.first.encoding).to eq(Encoding::UTF_8)
    end

    it "keeps non ASCII paths intact under a locale that is not UTF-8, such as LANG=C" do
      write("docs/réglement.md")
      track("docs/réglement.md")

      expect(with_default_external(Encoding::US_ASCII) { paths }).to eq([ "docs/réglement.md" ])
    end

    it "refuses to fall back to a filesystem walk when git cannot read the checkout" do
      write(".env", "SECRET=1\n")
      root.join(".git/HEAD").write("garbage\n")

      expect { described_class.new(root).files }
        .to raise_error(Varydn::Audit::Error, /\Agit could not read #{Regexp.escape(root.to_s)}: /)
    end

    it "reports a checkout on a machine without git" do
      allow(Open3).to receive(:capture3).and_raise(Errno::ENOENT)

      expect { described_class.new(root).files }
        .to raise_error(Varydn::Audit::Error, "#{root} is a git checkout, but git is not installed")
    end
  end

  context "with a plain directory" do
    def track(*); end

    it_behaves_like "an excluding walker"

    it "walks every file in sorted order" do
      write("app/models/patient.rb")
      write(".env", "SECRET=1\n")
      write("CLAUDE.md")

      repository = described_class.new(root)

      expect(repository).not_to be_git
      expect(paths(repository)).to eq([ ".env", "CLAUDE.md", "app/models/patient.rb" ])
    end

    it "prunes skipped directories at any depth, counting each once" do
      write("node_modules/react/index.js")
      write("engines/billing/tmp/cache/a.rb")
      write("engines/billing/lib/billing.rb")

      repository = described_class.new(root)

      expect(paths(repository)).to eq([ "engines/billing/lib/billing.rb" ])
      expect(repository.skipped["excluded_directory"]).to eq(2)
    end

    it "does not descend into a symlinked directory" do
      workspace.join("elsewhere").mkpath
      workspace.join("elsewhere/secret.rb").write("x\n")
      root.join("linked").make_symlink(workspace.join("elsewhere"))
      write("app/inside.rb")
      root.join("loop").make_symlink(root.join("app"))

      repository = described_class.new(root)

      expect(paths(repository)).to eq([ "app/inside.rb" ])
      expect(repository.skipped.values_at("outside_root", "not_a_file")).to eq([ 1, 1 ])
    end

    it "counts a dangling symlink as unreadable" do
      root.join("CLAUDE.md").make_symlink("missing.md")

      repository = described_class.new(root)

      expect(paths(repository)).to be_empty
      expect(repository.skipped["unreadable"]).to eq(1)
    end

    it "counts a directory it may not list as unreadable and continues" do
      write("app/models/patient.rb")
      write("locked/secret.rb")
      root.join("locked").chmod(0o000)

      repository = described_class.new(root)

      expect(paths(repository)).to eq([ "app/models/patient.rb" ])
      expect(repository.skipped["unreadable"]).to eq(1)
    ensure
      root.join("locked").chmod(0o755)
    end

    it "reports every reason, zero when unused, in a fixed order" do
      expect(described_class.new(root).skipped.keys).to eq(described_class::SKIP_REASONS)
    end

    it "reads the inventory once" do
      write("CLAUDE.md")
      repository = described_class.new(root)
      repository.files

      allow(Dir).to receive(:children).and_call_original
      repository.files
      repository.skipped

      expect(Dir).not_to have_received(:children)
    end
  end

  it "raises a one line error when the root cannot be resolved" do
    expect { described_class.new(workspace.join("missing")).files }
      .to raise_error(Varydn::Audit::Error, /\Acould not read .*missing: /)
  end
end
