RSpec.describe Varydn::Audit::Redaction do
  describe ".fingerprint" do
    # Produced by `varydn-cipher scan --format json` (varydn_cipher/scanner.rs)
    # over `app/models/user.rb` containing AWS_ACCESS_KEY = "AKIAIOSFODNN7EXAMPLE".
    # If this fails, the console can no longer match findings across the tools.
    it "matches the Rust scanner byte for byte" do
      excerpt = described_class.excerpt(%(  AWS_ACCESS_KEY = "AKIAIOSFODNN7EXAMPLE"),
                                        secrets: [ "AKIAIOSFODNN7EXAMPLE" ])

      expect(excerpt).to eq(%(AWS_ACCESS_KEY = "AKIA****************"))
      expect(described_class.fingerprint("secret.aws_access_key_id", "app/models/user.rb", excerpt))
        .to eq("b195fe41c843e665002dd7b4b091b5a8f6b1d4ab79a7b41e90402d3d525b3822")
    end

    it "separates fields so shifting text between them changes the digest" do
      expect(described_class.fingerprint("rule", "a/b", "c"))
        .not_to eq(described_class.fingerprint("rule", "a", "b/c"))
    end
  end

  describe ".mask" do
    it "keeps four characters of a long secret and caps the mask at sixteen" do
      expect(described_class.mask("ghp_#{"x" * 36}")).to eq("ghp_#{"*" * 16}")
    end

    it "masks the whole of a short secret" do
      expect(described_class.mask("hunter2pw")).to eq("*********")
    end

    it "keeps the prefix from the minimum length upward" do
      expect(described_class.mask("a" * 11)).to eq("*" * 11)
      expect(described_class.mask("abcdefghijkl")).to eq("abcd********")
    end
  end

  describe ".excerpt" do
    it "trims surrounding whitespace" do
      expect(described_class.excerpt("\t  value = 1  \n")).to eq("value = 1")
    end

    it "masks every occurrence of every secret" do
      line = "primary=sk_live_abcdefghijklmnop secondary=sk_live_abcdefghijklmnop token=passw0rd99"

      excerpt = described_class.excerpt(line, secrets: %w[sk_live_abcdefghijklmnop passw0rd99])

      expect(excerpt).to eq("primary=sk_l**************** secondary=sk_l**************** token=**********")
    end

    it "masks the longer of two overlapping secrets in full" do
      excerpt = described_class.excerpt("key=abcdefghijklmnopqrst", secrets: %w[abcdefghijkl abcdefghijklmnopqrst])

      expect(excerpt).to eq("key=abcd****************")
    end

    it "ignores blank and duplicate secrets" do
      expect(described_class.excerpt("plain", secrets: [ "", nil, "plain", "plain" ])).to eq("*****")
    end

    it "truncates long lines to the limit with a marker" do
      excerpt = described_class.excerpt("x" * 500)

      expect(excerpt.length).to eq(described_class::EXCERPT_LIMIT)
      expect(excerpt).to end_with("...")
    end

    it "masks before truncating so a secret at the cut never survives in part" do
      secret = "S3cr3tValueThatMustNotLeak0123456789"
      excerpt = described_class.excerpt("#{"x" * 190}#{secret}", secrets: [ secret ])

      expect(excerpt).not_to include(secret[4, 8])
      expect(excerpt.length).to eq(described_class::EXCERPT_LIMIT)
    end

    it "leaves lines within the limit untouched" do
      expect(described_class.excerpt("y" * 200)).to eq("y" * 200)
    end

    it "is idempotent, so rebuilding a finding does not change its fingerprint" do
      once = described_class.excerpt("  #{"z" * 300}  ", secrets: [ "zzzzzzzzzzzzzz" ])

      expect(described_class.excerpt(once)).to eq(once)
    end

    it "replaces invalid UTF-8 rather than raising" do
      expect(described_class.excerpt("name = \xFF\xFE")).to eq("name = ��")
    end
  end
end
