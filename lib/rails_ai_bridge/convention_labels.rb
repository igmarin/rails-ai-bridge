# frozen_string_literal: true

module RailsAiBridge
  # Human-readable labels for the +:architecture+ and +:patterns+ keys emitted by
  # {Introspectors::ConventionDetector}. One table for every renderer: +rails_get_conventions+
  # uses it, and the context-file conventions formatter should point here too.
  module ConventionLabels
    # @return [Hash{String => String}] architecture key => label
    ARCHITECTURE = {
      'api_only' => 'API-only mode (no views/assets)',
      'hotwire' => 'Hotwire (Turbo + Stimulus)',
      'graphql' => 'GraphQL API (app/graphql/)',
      'grape_api' => 'Grape API framework (app/api/)',
      'service_objects' => 'Service objects pattern (app/services/)',
      'form_objects' => 'Form objects (app/forms/)',
      'query_objects' => 'Query objects (app/queries/)',
      'presenters' => 'Presenters/Decorators',
      'view_components' => 'ViewComponent (app/components/)',
      'stimulus' => 'Stimulus controllers (app/javascript/controllers/)',
      'importmaps' => 'Import maps (no JS bundler)',
      'docker' => 'Dockerized',
      'kamal' => 'Kamal deployment',
      'ci_github_actions' => 'GitHub Actions CI'
    }.freeze

    # @return [Hash{String => String}] pattern key => label
    PATTERNS = {
      'sti' => 'Single Table Inheritance (STI)',
      'polymorphic' => 'Polymorphic associations',
      'soft_delete' => 'Soft deletes (paranoia/discard)',
      'versioning' => 'Model versioning/auditing',
      'state_machine' => 'State machines (AASM/workflow)',
      'multi_tenancy' => 'Multi-tenancy',
      'searchable' => 'Full-text search (Searchkick/pg_search/Ransack)',
      'taggable' => 'Tagging',
      'sluggable' => 'Friendly URLs/slugs',
      'nested_set' => 'Tree/nested set structures'
    }.freeze

    class << self
      # @param key [String] architecture key
      # @return [String] label, or the humanized key when unknown
      def architecture(key)
        ARCHITECTURE[key] || key.humanize
      end

      # @param key [String] pattern key
      # @return [String] label, or the humanized key when unknown
      def pattern(key)
        PATTERNS[key] || key.humanize
      end
    end
  end
end
