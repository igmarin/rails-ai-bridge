# frozen_string_literal: true

module RailsAiBridge
  # Backs +rails ai:query[section]+ (#378): runs the matching MCP tool class so
  # the CLI and the MCP server share one code path and one JSON contract
  # ({Tools::OutputSchemas}). Pure: returns a {Result}; the rake task prints it.
  #
  # Env: +FORMAT=json|text+, +STATIC=1+ (no boot, static-capable sections only),
  # and one upper-cased var per tool argument (+TABLE+, +MODEL+, +CONTROLLER+,
  # +DETAIL+, +LIMIT+, +OFFSET+, ...).
  #
  # @example
  #   RailsAiBridge::QueryCli.new(section: 'schema', env: ENV, root: Rails.root).call
  class QueryCli
    # Output and exit status for the rake task.
    Result = Data.define(:output, :status)

    # Turns a tool's +MCP::Tool::Response+ into a {Result}.
    Answer = Data.define(:response) do
      # @return [Result] compact JSON of +structuredContent+ (exit 0), or the tool's
      #   text (exit 1) when it answered with a message instead of data
      def json_result
        data = response.structured_content
        data ? Result.new(JSON.generate(data), 0) : Result.new(text, 1)
      end

      # @return [String]
      def text
        response.content.pluck(:text).join("\n")
      end
    end

    # section => [tool class, introspector key the tool reads]
    SECTIONS = {
      'schema' => [Tools::GetSchema, :schema],
      'models' => [Tools::GetModelDetails, :models],
      'routes' => [Tools::GetRoutes, :routes],
      'controllers' => [Tools::GetControllers, :controllers],
      'config' => [Tools::GetConfig, :config],
      'gems' => [Tools::GetGems, :gems],
      'conventions' => [Tools::GetConventions, :conventions],
      'tests' => [Tools::GetTestInfo, :tests],
      'stimulus' => [Tools::GetStimulus, :stimulus],
      'views' => [Tools::GetView, :views],
      'context' => [Tools::GetContext, :context]
    }.freeze

    # Sections whose tool has a JSON contract (+FORMAT=json+).
    JSON_SECTIONS = SECTIONS.select { |_, (tool, _)| Tools::OutputSchemas.for(tool.tool_name) }.keys.freeze

    # Sections answerable without booting the app (+STATIC=1+).
    STATIC_SECTIONS = SECTIONS.select { |_, (_, key)| StaticApp.static_available?(key) }.keys.freeze

    # @param section [String, nil] section name (see {SECTIONS})
    # @param env [Hash{String => String}] usually +ENV+
    # @param root [String, Pathname] app root, used for +STATIC=1+
    def initialize(section:, env:, root:)
      @section = section.to_s
      @env = env
      @root = root
    end

    # @return [Boolean] +true+ when +STATIC+ is truthy (the rake task then skips +:environment+)
    def static?
      %w[1 true yes y].include?(@env['STATIC'].to_s.downcase.strip)
    end

    # Checks everything that does not need the app, so the rake task can fail before booting.
    #
    # @return [String, nil] error message, or +nil+ when the request is valid
    def usage_error
      return "Unknown section '#{@section}'. Valid sections: #{SECTIONS.keys.join(', ')}" unless tool
      return 'FORMAT must be json or text' unless format
      return "FORMAT=json is supported for: #{JSON_SECTIONS.join(', ')}" if json? && JSON_SECTIONS.exclude?(@section)

      argument_error || static_error
    end

    # @return [Result]
    def call
      error = usage_error
      return Result.new(error, 1) if error

      answer = Answer.new(tool_response)
      json? ? answer.json_result : Result.new(answer.text, 0)
    end

    private

    def tool
      SECTIONS.dig(@section, 0)
    end

    # +max_tool_response_chars+ protects MCP transports; the CLI prints to a terminal or pipe,
    # so it lifts the cap for its own call (JSON stays whole and valid) and restores it afterwards.
    # :reek:TooManyStatements -- save, lift and restore the cap around the one call
    def tool_response
      config = RailsAiBridge.configuration
      cap = config.max_tool_response_chars
      config.max_tool_response_chars = nil
      run = -> { tool.call(**tool_arguments) }
      static? ? AppScope.with_app(StaticApp.new(@root), &run) : run.call
    ensure
      config.max_tool_response_chars = cap
    end

    # Integer arguments must parse. JSON answers carry the whole payload: schema listings exist only
    # at DETAIL=full and LIMIT/OFFSET are not applied, so those combinations are rejected.
    # :reek:TooManyStatements -- one guard per rule, read top to bottom; splitting hides the order
    # :reek:DuplicateMethodCall -- @env is a plain Hash lookup
    def argument_error
      bad = input_properties.filter_map { |name, spec| name.to_s.upcase if spec[:type] == 'integer' }
                            .find { |var| @env[var] && !@env[var].match?(/\A-?\d+\z/) }
      return "#{bad} must be an integer (got '#{@env[bad]}')" if bad
      return unless json? && %w[schema routes].include?(@section)
      return 'FORMAT=json ignores LIMIT and OFFSET; filter with TABLE= or CONTROLLER= instead' if @env['LIMIT'] || @env['OFFSET']

      detail = @env['DETAIL']
      return unless @section == 'schema' && !@env['TABLE'] && detail && detail != 'full'

      'FORMAT=json for a schema listing needs DETAIL=full (the default); use TABLE= for one table'
    end

    def static_error
      return if !static? || STATIC_SECTIONS.include?(@section)

      "#{@section} needs a booted app; STATIC=1 supports: #{STATIC_SECTIONS.join(', ')}"
    end

    def tool_arguments
      args = env_arguments
      args[:format] = format if input_properties.key?(:format)
      args[:detail] ||= 'full' if json? && @section == 'schema' && !args[:table]
      args
    end

    # One upper-cased env var per tool input property (FORMAT excluded); integers are cast.
    # +path+ (rails_get_view) reads VIEW_PATH: PATH is the shell's executable search path.
    def env_arguments
      input_properties.except(:format).each_with_object({}) do |(name, spec), args|
        value = @env[name == :path ? 'VIEW_PATH' : name.to_s.upcase]
        args[name] = spec[:type] == 'integer' ? Integer(value, 10) : value if value
      end
    end

    def input_properties
      tool.input_schema.to_h.fetch(:properties, {})
    end

    def format
      { 'json' => 'json', 'text' => 'markdown', 'markdown' => 'markdown' }[(@env['FORMAT'] || 'text').to_s.downcase]
    end

    def json?
      format == 'json'
    end
  end
end
