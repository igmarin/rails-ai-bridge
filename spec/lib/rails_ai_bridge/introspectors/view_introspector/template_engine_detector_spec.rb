# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::ViewIntrospector.const_get(:TemplateEngineDetector) do
  subject(:engines) { described_class.new(RailsAiBridge::Introspectors::PathResolver.new(app)).call }

  let(:root_path) { Dir.mktmpdir('rails-ai-bridge-engine-detector') }
  let(:views_dir) { Pathname.new(root_path).join('app/views') }
  let(:app) { double('Rails::Application', root: Pathname.new(root_path), paths: { 'app/views' => [views_dir.to_s] }) }

  before { FileUtils.mkdir_p(views_dir.join('posts')) }

  after { FileUtils.rm_rf(root_path) }

  it 'returns an empty list when there are no views' do
    expect(engines).to eq([])
  end

  it 'reports detected engines in fixed order' do
    %w[show.html.slim index.json.jbuilder edit.html.erb].each do |name|
      File.write(views_dir.join('posts', name), '')
    end

    expect(engines).to eq(%w[erb slim jbuilder])
  end
end
