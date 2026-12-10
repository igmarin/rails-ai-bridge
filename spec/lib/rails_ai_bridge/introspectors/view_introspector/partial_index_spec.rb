# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::ViewIntrospector.const_get(:PartialIndex) do
  subject(:index) { described_class.new }

  it 'treats shared and application partials (including nested ones) as shared' do
    index.add('shared/_footer.html.erb')
    index.add('application/nav/_menu.html.erb')
    index.add('application/_header.html.erb')

    expect(index.to_h).to eq(
      shared: ['_footer.html.erb', '_header.html.erb', '_menu.html.erb'],
      per_controller: {}
    )
  end

  it 'groups other partials by directory, sorted' do
    index.add('posts/_post.html.erb')
    index.add('posts/_form.html.erb')

    expect(index.to_h).to eq(shared: [], per_controller: { 'posts' => ['_form.html.erb', '_post.html.erb'] })
  end
end
