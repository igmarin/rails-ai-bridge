# frozen_string_literal: true

source 'https://rubygems.org'

# Specify your gem's dependencies in rails-ai-bridge.gemspec
gemspec

group :development, :test do
  gem 'archspec', '~> 1.3.1'
  gem 'bundler-audit', '~> 0.9'
  gem 'combustion', '~> 1.3'
  gem 'parallel_tests', '~> 5.9.0'
  # CI sets RAILS_VERSION per matrix job; without it this pin made every job run Rails 8.1.
  gem 'rails', "~> #{ENV.fetch('RAILS_VERSION', '8.1')}.0"
  # RubyCritic 4.12.0 requires Reek ~> 6.5.0, < 7.0.
  gem 'reek', '~> 6.5.0'
  gem 'rspec', '~> 3.13'
  gem 'rubocop', '~> 1.65'
  gem 'rubocop-performance', '~> 1.27'
  gem 'rubocop-rails', '~> 2.37'
  gem 'rubocop-rails-omakase', '~> 1.0'
  gem 'rubocop-rspec', '~> 3.10'
  # simplecov 1.3+ requires Ruby >= 3.3; the gem still supports Ruby 3.2 (see gemspec).
  simplecov_version = Gem::Version.new(RUBY_VERSION) >= Gem::Version.new('3.3') ? '~> 1.3.2' : '~> 1.2.0'
  gem 'simplecov', simplecov_version
  # Skunk 0.6 conflicts with RubyCritic's path_expander requirement; keep the newest compatible line.
  gem 'skunk', '~> 0.5'
  gem 'sqlite3', '~> 2.9', '>= 2.9.6'
end

# Mutation testing requires Ruby >= 3.3.
# mutant-rspec is installed via the mutation workflow's Gemfile-mutation, not here,
# to avoid breaking bundle resolution on Ruby 3.2 CI matrix.

gem 'webrick', '~> 1.9', group: %i[development test]
gem 'yard', '~> 0.9', group: :development
