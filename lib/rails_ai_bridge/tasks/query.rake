# frozen_string_literal: true

# rails ai:query[section] (#378) — loaded by rails_ai_bridge.rake.
namespace :ai do
  desc 'Print one section of app context from the MCP tools: rails "ai:query[schema]" FORMAT=json|text ' \
       'DETAIL=summary|standard|full TABLE=/MODEL=/CONTROLLER=... STATIC=1 (no boot: schema, gems, conventions, tests)'
  # No `=> :environment` dependency: STATIC=1 must skip the boot, so the task invokes it itself.
  task :query, [:section] do |_t, args| # rubocop:disable Rails/RakeEnvironment
    require 'rails_ai_bridge'

    root = defined?(Rails) && Rails.respond_to?(:root) && Rails.root ? Rails.root : Dir.pwd
    cli = RailsAiBridge::QueryCli.new(section: args[:section], env: ENV, root: root)
    usage_error = cli.usage_error
    abort usage_error if usage_error

    Rake::Task[:environment].invoke unless cli.static?
    result = cli.call
    abort result.output unless result.status.zero?

    puts result.output
  end
end
