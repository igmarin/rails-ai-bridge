# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module ContextSummary
      # Route and controller inventory lines for compact stack summaries.
      module RouteSummary
        extend self # rubocop:disable Style/ModuleFunction -- public methods must stay public when ContextSummary extends this module

        # @param context [Hash] full introspection hash
        # @return [Integer, nil] number of Ruby controller classes under +app/controllers+
        def introspected_controller_count(context)
          ctrl = context[:controllers]
          return nil unless ctrl.is_a?(Hash) && !ctrl[:error]

          count = (ctrl[:controllers] || {}).size
          count.positive? ? count : nil
        end

        # @param context [Hash]
        # @return [Integer, nil] distinct controller names referenced in the route set
        def route_target_controller_count(context)
          routes = context[:routes]
          return nil unless routes.is_a?(Hash) && !routes[:error]

          count = (routes[:by_controller] || {}).keys.size
          count.positive? ? count : nil
        end

        # One stack bullet for routes + controller inventory, aligned with +rails-controllers+ split files.
        #
        # @param context [Hash]
        # @return [String, nil] markdown line starting with "- Routes:" or +nil+ if no routes data
        def routes_stack_line(context)
          routes = context[:routes]
          return nil unless routes.is_a?(Hash) && !routes[:error]

          total = routes[:total_routes]
          ic = introspected_controller_count(context)
          rt = route_target_controller_count(context)

          if ic
            suffix =
              if rt && rt != ic
                " (#{rt} names in routing — can exceed class count when routes reference engines or non-file controllers)"
              else
                ''
              end
            "- Routes: #{total} total — #{ic} controller classes#{suffix}"
          elsif rt
            "- Routes: #{total} total — #{rt} route targets (controller inventory unavailable)"
          else
            "- Routes: #{total} total"
          end
        end

        # Bounded route focus lines for passive context. Shows busiest endpoint
        # areas without dumping the full route table.
        #
        # @param context [Hash] full introspection hash
        # @param limit [Integer] max controllers to render
        # @return [Array<String>] markdown lines without heading
        def route_focus_lines(context, limit: 5)
          RouteFocus.new(context, limit).lines
        end

        # Renders bounded route focus lines for compact passive context.
        class RouteFocus
          def initialize(context, limit)
            @routes = context[:routes]
            @limit = limit
          end

          # @return [Array<String>] bounded Markdown route-focus lines
          def lines
            return [] if controller_routes.empty?

            sorted_routes.first(bounded_limit).map { |controller, routes| route_line(controller, routes) }
          end

          private

          def controller_routes
            return {} unless @routes.is_a?(Hash) && !@routes[:error]

            by_controller = @routes[:by_controller]
            by_controller.is_a?(Hash) ? by_controller : {}
          end

          def sorted_routes
            controller_routes.sort_by { |controller, routes| [-route_count(routes), controller.to_s] }
          end

          def route_count(routes)
            Array(routes).size
          end

          def bounded_limit
            @limit.to_i.clamp(1, 20)
          end

          def route_line(controller, routes)
            "- #{controller}: #{route_count(routes)} routes — `rails_get_routes(controller:\"#{controller}\", detail:\"summary\")`"
          end
        end
        private_constant :RouteFocus
      end
      private_constant :RouteSummary
    end
  end
end
