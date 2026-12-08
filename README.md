# varydn-audit

Evidence report on AI coding agent governance for Rails repositories. It runs on
your machine against a local checkout and a read-only GitHub token. Nothing is
uploaded.

## Usage

```
varydn-audit assess PATH [--output DIR] [--fail-on LEVEL]
varydn-audit --version
varydn-audit --help
```

`--output DIR` writes `report.json`, for tooling and re-assessment diffs, and
`report.md`, for people. Both are mode 0600 and secret values in them are masked.

Exit status: `0` no findings at or above `--fail-on` (default `high`), `1` at
least one such finding, `2` usage or runtime error, `130` interrupted.

## What it reads

In a git checkout, only tracked files. Ignored files such as `.env` are never
opened. Outside git, every file under `PATH`. Either way it skips dependency
and build directories (`vendor`, `node_modules`, `tmp` and similar), binaries,
files over 8 MiB, and symlinks that resolve outside `PATH`. Every skipped
entry is counted by reason under `scan.skipped` in `report.json`.

## Development

```
bundle install
bundle exec rspec       # coverage gate: 90 line, 75 branch
bundle exec rubocop
gem build varydn-audit.gemspec --strict
```

Requires Ruby 3.3 or later. The gem has no runtime dependencies, and that is a
design constraint: the people running it should be able to audit everything it
loads.
