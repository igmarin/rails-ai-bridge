# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::Schema::StaticStructureSqlParser.const_get(:ForeignKeyParser) do
  subject(:parser) { described_class.new(tables) }

  let(:tables) { { 'posts' => { columns: [], indexes: [], foreign_keys: [] } } }

  it 'attaches a foreign key to the preceding ALTER TABLE target' do
    parser.parse?('ALTER TABLE ONLY public.posts')
    parser.parse?('    ADD CONSTRAINT fk_rails_1 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;')

    expect(tables['posts'][:foreign_keys]).to eq(
      [{ from_table: 'posts', to_table: 'users', column: 'user_id', primary_key: 'id', on_delete: 'CASCADE' }]
    )
  end

  it 'consumes a foreign key for an unknown table without recording it' do
    parser.parse?('ALTER TABLE ONLY public.missing')

    expect(parser.parse?('    ADD CONSTRAINT fk FOREIGN KEY (user_id) REFERENCES public.users(id);')).to be(true)
    expect(tables['posts'][:foreign_keys]).to be_empty
  end
end
