# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::Schema::StaticStructureSqlParser.const_get(:PartitionTracker) do
  subject(:tracker) { described_class.new(tables) }

  let(:empty_entry) { { columns: [], indexes: [], foreign_keys: [] } }
  let(:tables) { { 'events' => empty_entry.merge(columns: [{ name: 'id', type: 'bigint' }]) } }

  it 'marks a parent as partitioned from a follow-up PARTITION BY line' do
    tracker.close_body('events', ")\n")

    expect(tracker.followup?("PARTITION BY RANGE (created_at);\n")).to be(true)
    expect(tables['events']).to include(partitioned: true, partition_by: 'RANGE (created_at)')
  end

  it 'registers a child with inherited columns and a bound from a later line' do
    tracker.register_child('events_2024', empty_entry, parent: 'events', rest: '')
    tracker.followup?("FOR VALUES FROM ('2024-01-01') TO ('2025-01-01');\n")

    expect(tables['events_2024']).to include(
      columns: [{ name: 'id', type: 'bigint' }],
      partition_of: 'events',
      partition_bound: "FOR VALUES FROM ('2024-01-01') TO ('2025-01-01')"
    )
  end

  it 'stops waiting and declines an unrelated line' do
    tracker.close_body('events', ")\n")

    expect(tracker.followup?("CREATE INDEX idx ON public.events (id);\n")).to be(false)
    expect(tracker.followup?("PARTITION BY RANGE (id);\n")).to be(false)
  end
end
