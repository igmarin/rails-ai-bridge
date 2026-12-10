# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::ViewIntrospector.const_get(:TemplateIndex) do
  subject(:index) { described_class.new }

  it 'groups templates by directory and sorts them' do
    index.add('posts/show.html.erb')
    index.add('posts/index.html.erb')
    index.add('admin/users/edit.html.erb')

    expect(index.to_h).to eq(
      'posts' => ['index.html.erb', 'show.html.erb'],
      'admin/users' => ['edit.html.erb']
    )
  end

  it 'skips layouts and partials' do
    index.add('layouts/application.html.erb')
    index.add('posts/_form.html.erb')

    expect(index.to_h).to eq({})
  end
end
