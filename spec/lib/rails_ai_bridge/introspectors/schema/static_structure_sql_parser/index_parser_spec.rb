# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::Schema::StaticStructureSqlParser.const_get(:IndexParser) do
  subject(:parser) { described_class.new(tables) }

  let(:tables) { { 'users' => { columns: [], indexes: [], foreign_keys: [] } } }

  it 'adds the first simple column of a unique index to the named table' do
    expect(parser.parse?('CREATE UNIQUE INDEX idx_email ON public.users USING btree (email, org_id);')).to be(true)
    expect(tables['users'][:indexes]).to eq([{ name: 'idx_email', columns: ['email'], unique: true }])
  end

  it 'consumes expression indexes without recording them' do
    expect(parser.parse?('CREATE INDEX idx_lower ON public.users USING btree (lower(email));')).to be(true)
    expect(tables['users'][:indexes]).to be_empty
  end

  it 'returns false for non-index lines' do
    expect(parser.parse?('ALTER TABLE ONLY public.users')).to be(false)
  end
end
