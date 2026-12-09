# frozen_string_literal: true

require 'bundler/gem_tasks'
require 'rspec/core/rake_task'

RSpec::Core::RakeTask.new(:spec)

# Dev-only tasks live in rakelib/ (auto-loaded by rake, never by host apps).

task default: :spec
