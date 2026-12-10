# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::ViewIntrospector.const_get(:HelperExtractor) do
  subject(:helpers) { described_class.new(RailsAiBridge::Introspectors::PathResolver.new(app)).call }

  let(:root_path) { Dir.mktmpdir('rails-ai-bridge-helper-extractor') }
  let(:helpers_dir) { Pathname.new(root_path).join('app/helpers') }
  let(:app) { double('Rails::Application', root: Pathname.new(root_path), paths: { 'app/helpers' => [helpers_dir.to_s] }) }

  before do
    FileUtils.mkdir_p(helpers_dir.join('admin'))
    File.write(helpers_dir.join('posts_helper.rb'), "module PostsHelper\n  def title; end\n  def  byline(x); end\nend\n")
    File.write(helpers_dir.join('admin/users_helper.rb'), "module Admin::UsersHelper\n  def avatar; end\nend\n")
  end

  after { FileUtils.rm_rf(root_path) }

  it 'returns file and method names sorted by file' do
    expect(helpers).to eq([
                            { file: 'admin/users_helper.rb', methods: ['avatar'] },
                            { file: 'posts_helper.rb', methods: %w[title byline] }
                          ])
  end

  it 'skips files that cannot be read' do
    bad = helpers_dir.join('posts_helper.rb').to_s
    allow(File).to receive(:read).and_call_original
    allow(File).to receive(:read).with(bad).and_raise(StandardError, 'read error')

    expect(helpers.pluck(:file)).to eq(['admin/users_helper.rb'])
  end
end
