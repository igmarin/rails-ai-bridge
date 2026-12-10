# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Serializers::Providers::Collaborators::StackOverviewBuilder do
  describe '#build' do
    it 'omits the async and migrations lines when jobs and migrations are nil' do
      context = { schema: nil, models: nil, routes: nil, auth: nil, jobs: nil, migrations: nil }

      expect(described_class.new(context).build).to eq(['## Stack', ''])
    end
  end

  describe described_class::RouteFocusStackBuilder do
    let(:context) { { routes: {} } }

    it 'joins the first route focus lines without their bullet prefix' do
      allow(RailsAiBridge::Serializers::ContextSummary).to receive(:route_focus_lines)
        .with(context, limit: 3).and_return(['- GET /a', '- POST /b'])

      expect(described_class.build(context)).to eq('- Endpoint focus: GET /a; POST /b')
    end

    it 'returns nil when there is no route focus' do
      allow(RailsAiBridge::Serializers::ContextSummary).to receive(:route_focus_lines)
        .with(context, limit: 3).and_return([])

      expect(described_class.build(context)).to be_nil
    end
  end

  describe described_class::AsyncStackBuilder do
    it 'returns nil for nil jobs' do
      expect(described_class.build(nil)).to be_nil
    end

    it 'returns nil for an error payload' do
      expect(described_class.build({ error: 'x' })).to be_nil
    end

    it 'returns nil for an empty hash' do
      expect(described_class.build({})).to be_nil
    end

    it 'returns nil when every collection is empty or nil' do
      expect(described_class.build({ jobs: [], mailers: nil, channels: [] })).to be_nil
    end

    it 'counts only the non-empty collections' do
      expect(described_class.build({ jobs: %w[A B], mailers: %w[M], channels: nil }))
        .to eq('- Async: 2 jobs, 1 mailers')
    end
  end

  describe described_class::MigrationsStackBuilder do
    it 'returns nil for nil migrations' do
      expect(described_class.build(nil)).to be_nil
    end

    it 'returns nil for an error payload' do
      expect(described_class.build({ error: 'x' })).to be_nil
    end

    it 'reports zero pending when pending is nil' do
      expect(described_class.build({ total: 4, pending: nil })).to eq('- Migrations: 4 total, 0 pending')
    end

    it 'counts pending migrations' do
      expect(described_class.build({ total: 4, pending: %w[a] })).to eq('- Migrations: 4 total, 1 pending')
    end

    it 'renders a blank total for an empty hash' do
      expect(described_class.build({})).to eq('- Migrations:  total, 0 pending')
    end
  end
end
