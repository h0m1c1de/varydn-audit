# varydn-audit

Evidence report on AI coding agent governance for Rails repositories. It runs on
your machine against a local checkout and a read-only GitHub token. Nothing is
uploaded.

## Usage

```
varydn-audit assess PATH [--fail-on LEVEL]
varydn-audit --version
varydn-audit --help
```

Exit status: `0` no findings at or above `--fail-on` (default `high`), `1` at
least one such finding, `2` usage or runtime error, `130` interrupted.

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
