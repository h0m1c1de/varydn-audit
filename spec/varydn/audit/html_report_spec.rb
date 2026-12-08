RSpec.describe Varydn::Audit::HtmlReport do
  let(:hostile) { %(<script>alert("x")</script><img src="https://evil.example/x.png">) }

  def pull(title)
    {
      "number" => 7, "title" => title, "author" => "<b>dev</b>", "merged_at" => "2026-12-01T00:00:00Z",
      "agent_involvement" => { "status" => "none_detected", "agents" => [], "signals" => [] }, "approvals" => [],
      "human_approval" => false, "stale_approvals" => 0, "sensitive_paths" => [], "files_truncated" => false
    }
  end

  let(:report) do
    Varydn::Audit::Report.new(
      root: "/work/acme", started_at: Time.utc(2026, 12, 8), finished_at: Time.utc(2026, 12, 8),
      findings: [ build_finding(excerpt: hostile, file: "docs/<x>.md") ],
      pull_requests: { "status" => "evaluated", "pulls" => [ pull(hostile) ] },
      github: { "status" => "evaluated", "merged_pulls" => { "status" => "evaluated", "since" => "2026-11-01T00:00:00Z",
                                                             "max_pulls" => 200, "reached_max_pulls" => false } },
      notes: "Notes with </div><script>alert(1)</script>"
    )
  end

  let(:rendered) { described_class.new(report).render }

  it "escapes a pull request title, an excerpt, a path and the notes" do
    expect(rendered).to include("<td>&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;&lt;img src=&quot;https://")
    expect(rendered).to include("<code>docs/&lt;x&gt;.md:3</code>", "<code>&lt;b&gt;dev&lt;/b&gt;</code>")
    expect(rendered).to include("Notes with &lt;/div&gt;&lt;script&gt;alert(1)&lt;/script&gt;")
  end

  it "contains no script and no element a browser would load" do
    expect(rendered).not_to match(/<script/i)
    expect(rendered).not_to match(/<(img|iframe|object|embed|link|base|form|video|audio|source)\b/i)
  end

  # Escaped text cannot open a tag, so only real markup and the one style
  # block can make a request.
  it "references no external URL in src, href or CSS url()" do
    tags = rendered.scan(/<[a-z][^>]*>/i)
    styles = rendered.scan(%r{<style>(.*?)</style>}m).join + tags.join

    expect(tags.grep(/\b(?:src|href|action|srcset|poster|data)\s*=/i)).to be_empty
    expect(styles).not_to match(/url\(|@import/i)
    expect(rendered).to include("&lt;img src=&quot;https://evil.example/x.png&quot;&gt;")
  end

  it "forbids every load in its content security policy" do
    expect(rendered).to include(%(content="default-src 'none'; style-src 'unsafe-inline'"))
  end

  it "says in every section when it found nothing or could not evaluate" do
    empty = Varydn::Audit::Report.new(root: "/work/acme", findings: [], started_at: Time.utc(2026, 12, 8),
                                      finished_at: Time.utc(2026, 12, 8),
                                      agent_configuration: Varydn::Audit::Report::NOT_EVALUATED)

    expect(described_class.new(empty).render).to include(
      "No findings at any severity.", "No critical or high findings.", "The policy checks did not run.",
      "Not evaluated: GitHub was not read.", "None provided."
    )
    expect(described_class.new(empty).render.scan(%(<p class="empty">Not evaluated.</p>)).size).to eq(3)
  end

  it "turns backtick spans in its own prose into code" do
    expect(rendered).to include("Gitignored files, including <code>.env</code>, were not opened.")
  end
end
