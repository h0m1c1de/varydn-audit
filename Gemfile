source "https://rubygems.org"

gemspec

group :development, :test do
  gem "json_schemer", "~> 2.4", require: false
  gem "rake", "~> 13.2"
  gem "rspec", "~> 3.13"
  gem "simplecov", "~> 0.22", require: false
  gem "webmock", "~> 3.25", require: false
  # Ruby 3.3's json requires ostruct, which Bundler warns about on stderr
  # unless the bundle names it. Users running the gem outside Bundler see no warning.
  gem "ostruct", "~> 0.6"
end

# Kept out of the test run in CI: rubocop pulls in a newer prism than the
# default gem each Ruby ships, which would hide what users actually load.
group :lint do
  gem "rubocop", "~> 1.75", require: false
end
