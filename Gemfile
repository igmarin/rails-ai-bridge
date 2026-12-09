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
  # ActiveSupport 7.1.x and 8.0.x pass `quirks_mode:` to JSON.generate, which json 3.x rejects.
  gem 'json', '< 3' if %w[7.1 8.0].include?(ENV.fetch('RAILS_VERSION', nil))
  gem 'reek', '~> 6.5.0'
  gem 'rspec', '~> 3.13'
  gem 'rubocop', '~> 1.65'
  gem 'rubocop-performance', '~> 1.27'
  gem 'rubocop-rails', '~> 2.37'
  gem 'rubocop-rspec', '~> 3.10'
  gem 'simplecov', '~> 1.3.2'
  gem 'sqlite3', '~> 2.9', '>= 2.9.6'
end

# mutant-rspec is installed via the mutation workflow's Gemfile-mutation, not here.

gem 'webrick', '~> 1.9', group: %i[development test]
gem 'yard', '~> 0.9', group: :development
