# frozen_string_literal: true

# Mutant runs the selected specs once per mutation; coverage tracking there only slows each run.
unless ENV['MUTANT']
  require 'simplecov'
  SimpleCov.start do
    enable_coverage :branch
    minimum_coverage line: 90, branch: 90 if (ENV['CI'] || ENV.fetch('COVERAGE', nil)) && !ENV['PERF']
    skip 'spec'
    # Per-worker dummy app copies live under tmp/, so they escape the skip above;
    # unskipped they accumulate in coverage/.resultset.json and trigger SimpleCov's
    # "don't exist on this filesystem" warnings in runs that merge stale entries.
    skip(%r{tmp/parallel-internal-\d+})
  end
end

require_relative 'reek_helper'
require 'bundler/setup'
require 'combustion'
require 'fileutils'

# parallel_tests support: each parallel worker boots its own copy of the dummy
# app so concurrent workers never share files on disk (the shared app races
# when parallel workers write fixture files, e.g. db/migrate or app/models).
# TEST_ENV_NUMBER is '' for the first worker and '2','3',... afterwards; a
# serial run (no TEST_ENV_NUMBER) keeps the shared spec/internal path.
test_env_number = ENV.fetch('TEST_ENV_NUMBER', nil)
worker_index = nil
if test_env_number.nil?
  # Resolve the dummy app under project ./spec/internal (gem default "/spec/internal" is an absolute path).
  Combustion.path = 'spec/internal'
else
  worker_index = test_env_number.empty? ? 1 : Integer(test_env_number)
  # Live under tmp/ (outside the spec/ tree) so parallel_tests file discovery
  # does not pick up the dummy app's own spec files once per worker.
  Combustion.path = File.join('tmp', "parallel-internal-#{worker_index}")
  FileUtils.rm_rf(Combustion.path)
  FileUtils.mkdir_p(File.dirname(Combustion.path))
  FileUtils.cp_r('spec/internal', Combustion.path)
end

Combustion.initialize! :active_record, :action_controller do
  config.eager_load = false
end

# Combustion schedules DB setup in a +to_prepare+ hook; RSpec examples can run before
# that fires, leaving :memory: SQLite empty. Load schema synchronously for deterministic specs.
Combustion::Database.setup

require 'rails_ai_bridge'
require 'active_support/testing/time_helpers'

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.include ActiveSupport::Testing::TimeHelpers

  config.shared_context_metadata_behavior = :apply_to_host_groups
  config.filter_run_when_matching :focus
  config.filter_run_excluding perf: true unless ENV['PERF']
  config.example_status_persistence_file_path = worker_index ? "spec/examples-#{worker_index}.txt" : 'spec/examples.txt'
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed
end
