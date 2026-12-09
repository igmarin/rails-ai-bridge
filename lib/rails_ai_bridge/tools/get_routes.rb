# frozen_string_literal: true

module RailsAiBridge
  module Tools
    # MCP tool listing routes with optional controller filter, detail level, and pagination.
    class GetRoutes < BaseTool
      tool_name 'rails_get_routes'
      description 'Get all routes for the Rails app, optionally filtered by controller. Shows HTTP verb, path, controller#action, ' \
                  'Rails URL helper (when the route set defines one), and required params. Supports detail levels and pagination.'

      input_schema(
        properties: {
          controller: {
            type: 'string',
            description: "Filter routes by controller name (e.g. 'users', 'api/v1/posts')."
          },
          detail: {
            type: 'string',
            enum: %w[summary standard full],
            description: 'Detail level. summary: per-controller counts plus a sample helper. standard: paths, helpers, and ' \
                         'required params (default). full: table including helpers and required params.'
          },
          limit: {
            type: 'integer',
            description: 'Max routes to return. Default: depends on detail level.'
          },
          offset: {
            type: 'integer',
            description: 'Skip routes for pagination. Default: 0.'
          },
          format: {
            type: 'string',
            enum: %w[json markdown],
            description: 'Output format. Default: markdown.'
          }
        }
      )

      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      # @param controller [String, nil] filter by controller path/name
      # @param detail [String] +summary+, +standard+, or +full+
      # @param limit [Integer, nil] max routes to include
      # @param offset [Integer] pagination offset
      # @param _server_context [Object, nil] reserved for MCP transport metadata (unused)
      # @return [MCP::Tool::Response] markdown routes output or an error message
      def self.call(controller: nil, detail: 'standard', limit: nil, offset: 0, format: 'markdown', _server_context: nil)
        routes = cached_section(:routes)
        return text_response('Route introspection not available. Add :routes to introspectors.') unless routes
        return text_response("Route introspection failed: #{routes[:error]}") if routes[:error]

        formatter = ResponseFormatter.new(routes, controller: controller, detail: detail, limit: limit, offset: offset,
                                                  format: format)
        return text_response(formatter.filter_error_message) if formatter.filter_error?
        return json_response(formatter.json_payload) if format == 'json'

        text_response(formatter.format)
      end

      # @private
      # Formats +:routes+ introspection for {GetRoutes}.
      class ResponseFormatter
        def initialize(routes, controller:, detail:, limit:, offset:, format:)
          @routes = routes
          @controller = controller
          @detail = detail
          @limit = limit
          @offset = [offset.to_i, 0].max
          @format = format
          @by_controller = filter_by_controller
        end

        def filter_error?
          @controller && @by_controller.empty?
        end

        def filter_error_message
          "No routes for '#{@controller}'. Controllers: #{@routes[:by_controller].keys.sort.join(', ')}"
        end

        def format
          return json_payload.to_json if @format == 'json'

          case @detail
          when 'summary' then format_summary
          when 'standard' then format_standard
          when 'full' then format_full
          else "Unknown detail level: #{@detail}. Use summary, standard, or full."
          end
        end

        # @return [Hash] JSON answer: route count, offset and routes grouped by controller
        def json_payload
          {
            total: route_count,
            offset: @offset,
            controllers: @by_controller.sort.to_h
          }
        end

        private

        def filter_by_controller
          return @routes[:by_controller] || {} unless @controller

          (@routes[:by_controller] || {}).select { |k, _| k.downcase.include?(@controller.downcase) }
        end

        def format_summary
          lines = ["# Routes Summary (#{route_count} total)", '']
          @by_controller.keys.sort.each do |ctrl|
            actions = @by_controller[ctrl]
            verbs = actions.map { |r| r[:verb] }.tally.map { |v, c| "#{c} #{v}" }.join(', ')
            line = "- **#{ctrl}** — #{actions.size} routes (#{verbs})"
            sample = summary_sample(actions)
            line = "#{line} — e.g. #{sample}" if sample
            lines << line
          end
          lines << '' << "API namespaces: #{@routes[:api_namespaces].join(', ')}" if @routes[:api_namespaces]&.any?
          lines << '' << '_Use `controller:"name"` to see routes for a specific controller._'
          lines.join("\n")
        end

        def format_standard
          limit = @limit.to_i
          limit = 100 if limit <= 0
          lines = ["# Routes (#{route_count} total)", '']
          count = 0
          @by_controller.sort.each do |ctrl, actions|
            next if count >= @offset + limit

            ctrl_lines = []
            actions.each do |r|
              count += 1
              next if count <= @offset
              break if count > @offset + limit

              ctrl_lines << "- `#{r[:verb]}` `#{r[:path]}` → #{r[:action]}#{standard_route_suffix(r)}"
            end
            next unless ctrl_lines.any?

            lines << "## #{ctrl}"
            lines.concat(ctrl_lines)
            lines << ''
          end
          lines << next_offset_hint(limit) if next_page?(limit)
          lines << '_Use `detail:"summary"` for overview, or `detail:"full"` for route names._' if route_count > limit
          lines.join("\n")
        end

        def format_full
          limit = @limit.to_i
          limit = 200 if limit <= 0
          lines = ["# Routes Full Detail (#{route_count} total)", '']
          lines << '| Verb | Path | Controller#Action | Helper | Params |'
          lines << '|------|------|-------------------|--------|--------|'
          count = 0
          @by_controller.sort.each do |ctrl, actions|
            actions.each do |r|
              count += 1
              next if count <= @offset
              break if count > @offset + limit

              lines << full_route_row(ctrl, r)
            end
          end
          lines << '' << "## API namespaces: #{@routes[:api_namespaces].join(', ')}" if @routes[:api_namespaces]&.any?
          lines << next_offset_hint(limit) if next_page?(limit)
          lines.join("\n")
        end

        # One compact example per controller: prefer a named helper when present.
        #
        # @param actions [Array<Hash>] routes for one controller
        # @return [String, nil]
        def summary_sample(actions)
          route = actions.find { |item| item[:helper].present? } || actions.first
          compact_route_line(route) if route
        end

        # Compact summary line: verb + path + helper name (no required params).
        #
        # @param route [Hash] presented route
        # @return [String]
        def compact_route_line(route)
          parts = [route[:verb], "`#{route[:path]}`"]
          parts << "`#{route[:helper]}`" if route[:helper]
          parts.join(' ')
        end

        # @param route [Hash] presented route
        # @return [String] helper and required params suffix, or empty string
        def standard_route_suffix(route)
          helper = route[:helper]
          return '' if helper.blank?

          params = Array(route[:required_params])
          suffix = " (`#{helper}`"
          suffix += ", #{params.join(', ')}" if params.any?
          "#{suffix})"
        end

        # @param controller [String] controller path
        # @param route [Hash] presented route
        # @return [String] markdown table row
        def full_route_row(controller, route)
          helper = route[:helper].presence || '-'
          params = Array(route[:required_params])
          params_cell = params.any? ? params.join(', ') : '-'
          "| #{route[:verb]} | `#{route[:path]}` | #{controller}##{route[:action]} | #{helper} | #{params_cell} |"
        end

        # @param limit [Integer] maximum route rows requested for the current page
        # @return [Boolean] true when another page of filtered route rows exists
        def next_page?(limit)
          @offset + limit < route_count
        end

        # @param limit [Integer] maximum route rows requested for the current page
        # @return [String] markdown hint showing the next +offset+ value to request
        def next_offset_hint(limit)
          "_Showing #{displayed_route_count(limit)} of #{route_count}. Use `offset:#{@offset + limit}` for more._"
        end

        # @param limit [Integer] maximum route rows requested for the current page
        # @return [Integer] number of route rows displayed on this page
        def displayed_route_count(limit)
          [route_count - @offset, limit].min
        end

        # @return [Integer] number of route rows after any controller filter is applied
        def route_count
          @route_count ||= @by_controller.values.sum(&:size)
        end
      end
    end
  end
end
