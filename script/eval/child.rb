# frozen_string_literal: true

# One measurement in one fresh process: boot an app copy, run a single cold
# introspect or generate_context, print one JSON line. Spawned by measure.rb
# and scale.rb; not meant to be run by hand.
#
#   ruby child.rb MODE KIND APP_DIR PRESET GEM_LIB [RUBYDEX] [ONLY]
#
# MODE    introspect | generate
# KIND    combustion (spec/internal-style dummy app) | rails (config/environment.rb)
# RUBYDEX on | off (default on)
# ONLY    comma-separated introspector keys (introspect mode only)

mode, kind, app_dir, preset, gem_lib, rubydex, only = ARGV
abort 'usage: child.rb MODE KIND APP_DIR PRESET GEM_LIB [RUBYDEX] [ONLY]' unless gem_lib

require 'bundler/setup' # before any other require, so the app's lockfile picks gem versions
require 'fileutils'
require 'json'
# Put the gem under test first so a v5.5.0 checkout wins over the bundle's gemspec path.
$LOAD_PATH.unshift(gem_lib)

clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
boot_start = clock.call

if kind == 'combustion'
  require 'combustion'
  require 'rails_ai_bridge'
  # spec/internal tracks an RSpec file inside app/helpers; eager_load! outside RSpec
  # raises LoadError on its `require 'spec_helper'`. It is not app code, so drop it.
  FileUtils.rm_f(File.join(app_dir, 'app/helpers/application_helper_spec.rb'))
  Dir.chdir(File.dirname(app_dir))
  Combustion.path = File.basename(app_dir)
  Combustion.initialize!(:active_record, :action_controller, :action_view, :active_job, :action_mailer) do
    config.eager_load = false
  end
  Combustion::Database.setup
else
  Dir.chdir(app_dir)
  require File.join(app_dir, 'config', 'environment')
  require 'rails_ai_bridge'
end

loaded_from = $LOADED_FEATURES.grep(%r{/rails_ai_bridge\.rb\z}).first.to_s
abort "rails_ai_bridge loaded from #{loaded_from}, expected #{gem_lib}" unless loaded_from.start_with?(gem_lib)

boot_s = clock.call - boot_start
config = RailsAiBridge.configuration
config.preset = preset.to_sym
config.rubydex_enabled = (rubydex != 'off')

result = { version: RailsAiBridge::VERSION, ruby: RUBY_VERSION, rails: Rails.version, boot_s: boot_s,
           rubydex_available: RailsAiBridge::RubydexAdapter.available? }
start = clock.call
if mode == 'introspect'
  only_keys = only.to_s.empty? ? nil : only.split(',').map(&:to_sym)
  context = RailsAiBridge.introspect(only: only_keys)
  result[:seconds] = clock.call - start
  models = context[:models]
  # A failed models section must not look like a successful zero-model app.
  abort "models introspection failed: #{models[:error]}" if models.is_a?(Hash) && models.key?(:error)
  result[:model_count] = models.is_a?(Hash) ? models.size : 0
else
  files = RailsAiBridge.generate_context
  result[:seconds] = clock.call - start
  root = "#{File.realpath(app_dir)}/"
  result[:files] = (files[:written] + files[:skipped]).uniq.map do |path|
    real = File.realpath(path)
    { path: real.delete_prefix(root), lines: File.foreach(real).count, bytes: File.size(real) }
  end
end

puts "EVAL_JSON #{JSON.generate(result)}"
