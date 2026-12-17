# varydn-audit

Evidence report on AI coding agent governance for Rails repositories. It runs on
your machine against a local checkout and a read-only GitHub token, and writes a
report you can hand to an assessor or a buyer.

## Nothing leaves your machine

The repository is read from your local checkout. The only network requests are
`GET` requests to `https://api.github.com` for the repository you name, made
with your token. The client refuses any other host, including in pagination
links and redirects. There is no telemetry, no upload and no Varydn service
involved. The reports and the cached GitHub responses are written only to the
output directory you choose, in files only your account can read.

## Install

Requires Ruby 3.3 or later. The gem has no runtime dependencies.

Each release is a git tag, `v0.1.3` for this version, with the built gem and its
SHA-256 checksum attached to the GitHub release of that tag. Download both,
check the gem against the checksum, then install the file you checked:

```
gh release download v0.1.3 --repo h0m1c1de/varydn-audit --pattern 'varydn-audit-0.1.3.gem' --pattern SHA256SUMS
shasum -a 256 -c SHA256SUMS
gem install --local ./varydn-audit-0.1.3.gem
varydn-audit --version
```

`shasum -c` must print `varydn-audit-0.1.3.gem: OK`. On Linux, `sha256sum -c
SHA256SUMS` does the same. Do not install a gem whose checksum does not match.

The checksum is also in the release notes. It cannot be printed in this README,
since the README is inside the gem it would describe.

To read the source you are installing, check out the tag:
`git clone --branch v0.1.3 https://github.com/h0m1c1de/varydn-audit.git`.
`script/build-release` on that checkout rebuilds the gem with the tagged
commit's timestamps.

## Run an assessment

```
cd ~/src
export GITHUB_TOKEN=github_pat_...    # see below; or sign in with `gh auth login`
varydn-audit assess your-app --output your-app-assessment
```

This writes three files into `your-app-assessment`:

- `report.html`, the report for people: one self-contained page with no
  scripts and no external requests. Print it to PDF from a browser.
- `report.md`, the same report as Markdown.
- `report.json`, for tooling and for comparing assessments.

Add `--notes FILE` to include your own manual review notes, Markdown, as the
report's last section.

The local scan takes seconds. Reading a few hundred merged pull requests from
GitHub takes a few minutes; the command says so before it starts. Responses are
cached in the output directory, so running again against the same directory
makes no requests. `--refresh` asks GitHub again.

Exit status: `0` no findings at or above `--fail-on` (default `high`), `1` at
least one such finding, `2` usage or runtime error, `130` interrupted.

```
varydn-audit assess PATH [--output DIR] [--notes FILE] [--fail-on LEVEL]
                         [--github OWNER/NAME | --no-github] [--refresh]
                         [--since DAYS|DATE] [--max-prs N]
varydn-audit diff OLD.json NEW.json [--json] [--fail-on LEVEL]
varydn-audit --version
varydn-audit --help
```

`--github OWNER/NAME` names the repository when the checkout's `origin` is not
on github.com. `--since` and `--max-prs` set the pull request sample, by default
the last 90 days and at most 200.

## The GitHub token

The token comes from `GITHUB_TOKEN`, or else from `gh auth token` when the
GitHub CLI is signed in. It is never accepted as a flag, since flags land in
shell history, and it is never written to disk or into a report.

Use a fine-grained personal access token limited to the one repository, with
read-only access. Create it at GitHub, Settings, Developer settings, Personal
access tokens, Fine-grained tokens. Under Repository access choose "Only select
repositories" and pick the repository. Then grant these repository permissions,
all **Read-only**:

| Permission | What it reads | Without it |
| --- | --- | --- |
| Metadata | The repository, its default branch, and the rulesets that apply to that branch. GitHub grants it to every fine-grained token. | Nothing is read from GitHub. The report's GitHub sections say "not evaluated" and why; the local findings stand. |
| Pull requests | Merged pull requests in the window: each one's reviews, commits and changed file names. | The pull request sample is not evaluated, nor are the checks built on it: bot approvals, and agent changes to sensitive files merged without human approval. Agents observed in pull requests are not listed. |
| Administration | Classic branch protection on the default branch, and who may bypass the rulesets. | The report says which parts were not readable and names this permission. Checks that need them say "could not evaluate"; ruleset rules are still read. Nothing unreadable is ever reported as absent. |

Contents is not needed: the code is read from your checkout, never from GitHub.

Administration read is the permission people hesitate over, so to be precise: it
is read-only and lets the token see repository settings such as branch
protection. It cannot change them. If you leave it out, the assessment still
runs and the report shows exactly what that cost.

With `--no-github` no token is used and nothing is requested.

## What it reads from your checkout

In a git checkout, only tracked files. Ignored files such as `.env` are never
opened. Outside git, every file under `PATH`. Either way it skips dependency
and build directories (`vendor`, `node_modules`, `tmp` and similar), binaries,
files over 8 MiB, and symlinks that resolve outside `PATH`. Every skipped entry
is counted by reason under `scan.skipped` in `report.json`.

Secret values found in files are masked in every report. Report files are
written mode 0600, and the cached GitHub responses are kept 0600 in a 0700
directory, `.varydn-audit`, inside the output directory.

## Comparing assessments

```
varydn-audit diff before/report.json after/report.json
```

Lists findings that are new, resolved and persisting, matched by fingerprint, so
a finding whose line moved still persists. `--json` prints the comparison as
JSON. `--fail-on LEVEL` exits 1 only when a new finding is at or above LEVEL,
for refusing regressions while known findings are worked off. Both reports must
come from the same `schema_version`; otherwise it exits 2 and says so.

## Development

```
bundle install
bundle exec rspec       # coverage gate: 90 line, 75 branch
bundle exec rubocop
gem build varydn-audit.gemspec --strict
```

The gem has no runtime dependencies, and that is a design constraint: the
people running it should be able to audit everything it loads.

### Releasing

1. Bump `Varydn::Audit::VERSION`, merge, and tag the merge commit `vX.Y.Z`.
2. On a clean checkout of the tag, run `script/build-release`. It writes
   `pkg/varydn-audit-X.Y.Z.gem` and `pkg/SHA256SUMS`.
3. Create the GitHub release for the tag with both files attached and the
   checksum in its notes.

## License

MIT. See [LICENSE](LICENSE).
