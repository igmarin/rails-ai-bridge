# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::Schema::StaticStructureSqlParser.const_get(:ColumnParser) do
  it 'returns the column name and bare SQL type' do
    expect(described_class.parse("    email character varying DEFAULT ''::character varying NOT NULL,\n"))
      .to eq(name: 'email', type: 'character varying')
  end

  it 'returns nil for table-level constraint lines' do
    expect(described_class.parse("    CONSTRAINT users_pkey PRIMARY KEY (id)\n")).to be_nil
  end
end
