# frozen_string_literal: true

require 'spec_helper'

# 5.6 is non-breaking: a host initializer written for 5.5 that sets every
# configuration key must still boot. The key list is a snapshot of the 5.5.0
# setters (flat DSL plus sub-object-only keys); do not derive it at runtime.
RSpec.describe 'Host initializer setting every 5.5 config key' do
  around do |example|
    saved = RailsAiBridge.configuration
    saved_app_config = Rails.application.config.rails_ai_bridge if Rails.application.config.respond_to?(:rails_ai_bridge)
    RailsAiBridge.configuration = RailsAiBridge::Configuration.new
    RailsAiBridge.deprecator.silence { example.run }
  ensure
    RailsAiBridge.configuration = saved
    Rails.application.config.rails_ai_bridge = saved_app_config
  end

  def apply_5_5_initializer
    RailsAiBridge.configure do |config|
      apply_auth_and_server_keys(config)
      apply_introspection_keys(config)
      apply_mcp_and_registry_keys(config)
      apply_context_provider_keys(config)
      apply_rubydex_static_analysis_and_output_keys(config)
    end
  end

  def apply_auth_and_server_keys(config)
    # Config::Auth
    config.http_mcp_token = 'secret-token'
    config.allow_auto_mount_in_production = true
    config.mcp_token_resolver = ->(_token) { true }
    config.mcp_jwt_decoder = ->(_token) {}
    # Config::Server
    config.server_name = 'host-app'
    config.server_version = '1.2.3'
    config.http_path = '/ai/mcp'
    config.http_bind = '127.0.0.1'
    config.http_port = 7000
    config.auto_mount = true
    config.enable_data_tools = true
    config.additional_tools = []
    config.additional_resources = {}
  end

  def apply_introspection_keys(config)
    # Config::Introspection
    config.introspectors = %i[schema models routes]
    config.preset = :full
    config.excluded_paths = %w[node_modules tmp]
    config.excluded_models = %w[ApplicationRecord]
    config.core_models = %w[User]
    config.excluded_tables = %w[audits]
    config.disabled_introspection_categories = %i[ui_stack]
    config.cache_ttl = 60
    config.max_files_per_path = 1000
    config.expose_credentials_key_names = true
    config.additional_introspectors = {}
    config.search_code_allowed_file_types = %w[rb erb]
    config.search_code_pattern_max_bytes = 1024
    config.search_code_timeout_seconds = 3.0
    config.snapshot_ttl = 10
    config.cache_warm_on_boot = false
    config.parallel_introspection = true
    config.parallel_pool_size = 2
    config.parallel_timeout_seconds = 5
  end

  def apply_mcp_and_registry_keys(config)
    # Config::Mcp (flat)
    config.rate_limit_max_requests = 100
    config.rate_limit_window_seconds = 30
    config.http_log_json = true
    config.require_http_auth = true
    config.tool_result_cache_ttl = 15
    config.rate_limiter = nil
    config.rate_limiter_key_prefix = 'host:rl'
    # Config::Mcp (sub-object only)
    config.mcp.mode = :production
    config.mcp.security_profile = :strict
    config.mcp.authorize = ->(_context, _request) { true }
    config.mcp.require_auth_in_production = true
    config.mcp.cors_origins = ['https://app.example.com']
    # Config::Registry
    config.lockfile_path = 'config/rails_ai_bridge/skills.lock'
    config.lockfile_verification = :warn
    config.registry.registry_manifest_path = 'config/rails_ai_bridge/registry.yml'
    config.registry.skill_cache_dir = 'tmp/skill_cache'
    config.registry.skill_packs = []
    config.registry.local_registry_paths = []
    config.registry.resolver_ttl = 600
    config.registry.git_pull_ttl = 3600
    config.registry.git_timeout = 10
    config.registry.auto_load_dependencies = false
  end

  def apply_context_provider_keys(config)
    # Config::ContextProviders
    config.context_providers.enabled = true
    config.context_providers.allowed_hosts = ['context.example.com']
    config.context_providers.allowed_loopback_ports = [3000]
    config.context_providers.timeout_seconds = 5
    config.context_providers.aggregation_budget_seconds = 10
    config.context_providers.max_response_bytes = 65_536
    config.context_providers.max_providers = 2
    config.context_providers.max_tools_per_provider = 4
    config.context_providers.max_resolved_addresses = 4
    config.context_providers.allow_private_networks = false
    config.context_providers.auth_resolver = ->(_provider) {}
  end

  def apply_rubydex_static_analysis_and_output_keys(config)
    # Config::Rubydex
    config.rubydex_enabled = false
    config.rubydex_index_path = 'tmp/rubydex'
    config.semantic_introspector_enabled = true
    config.semantic_context_depth = :full
    config.rubydex_incremental_threshold = 0.5
    config.rubydex_persist_index = true
    # Config::StaticAnalysis
    config.confidence_tags_enabled = false
    config.prism_enabled = true
    config.prism_max_files = 100
    # Config::Output
    config.output_dir = 'tmp/ai'
    config.context_mode = :full
    config.claude_max_lines = 200
    config.max_tool_response_chars = 50_000
    config.assistant_overrides_path = 'config/rails_ai_bridge/overrides.md'
    config.copilot_compact_model_list_limit = 3
    config.codex_compact_model_list_limit = 2
    config.watcher_formats = %i[claude devin]
    config.managed_region = true
    config.anti_hallucination_rules = false
    config.legacy_agent_files = true
  end

  def run_engine_initializers
    # The gem's own initializers only; the middleware one would insert into the frozen test stack.
    names = %w[rails_ai_bridge.deprecator rails_ai_bridge.setup]
    RailsAiBridge::Engine.initializers.select { |init| names.include?(init.name) }.each do |initializer|
      initializer.run(Rails.application)
    end
  end

  it 'applies, runs the engine initializers, and builds the MCP server without error' do
    expect do
      apply_5_5_initializer
      run_engine_initializers
      RailsAiBridge.validate_auto_mount_configuration!
      RailsAiBridge::Server.new(Rails.application).build
    end.not_to raise_error
  end

  it 'leaves every 5.6 key at its 5.5-equivalent default' do
    apply_5_5_initializer
    config = RailsAiBridge.configuration

    expect(config).to have_attributes(context_layout: :per_assistant, context_byte_budget: nil,
                                      omit_tool_table_with_mcp: false, next_call_hints: false,
                                      excluded_tools: [])
  end
end
