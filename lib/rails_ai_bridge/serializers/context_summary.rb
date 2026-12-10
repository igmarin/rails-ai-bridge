# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    # Shared stack metrics so compact outputs stay consistent with split rule files
    # (e.g. +# Controllers (N)+ uses {ControllerIntrospector}, not +routes[:by_controller]+ alone).
    #
    # A facade composed of focused modules under +context_summary/+. Callers keep
    # using +ContextSummary.<method>+; the modules themselves are private constants.
    module ContextSummary
      extend RouteSummary
      extend ModelRanking
      extend TestCommands
      extend ColumnSummary
      extend ConfigFileFilter
      extend PerformanceSecurity
      extend DatabaseSizeLookup

      # @see ColumnSummary::HOUSEKEEPING_COLUMNS
      HOUSEKEEPING_COLUMNS = ColumnSummary::HOUSEKEEPING_COLUMNS

      # @see TestCommands::TEST_COMMANDS
      TEST_COMMANDS = TestCommands::TEST_COMMANDS
    end
  end
end
