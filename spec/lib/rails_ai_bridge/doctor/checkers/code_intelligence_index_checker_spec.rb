# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe RailsAiBridge::Doctor::Checkers::CodeIntelligenceIndexChecker do
  subject(:result) { described_class.new(app).call }

  let(:root) { Pathname.new(Dir.mktmpdir('doctor-index-')) }
  let(:app) { double('Rails::Application', root: root) }
  let(:head_epoch) { 1_700_000_000 }

  before do
    allow(RailsAiBridge::Introspectors::IndexFreshness).to receive(:head_commit_epoch).with(root.to_s).and_return(head_epoch)
  end

  after { FileUtils.rm_rf(root) }

  def write_index(relative, epoch)
    full = root.join(relative)
    FileUtils.mkdir_p(full.dirname)
    File.write(full, '')
    File.utime(epoch, epoch, full)
  end

  it 'passes when no index exists (both tools are optional)' do
    expect(result).to have_attributes(name: 'Code intelligence index', status: :pass,
                                      message: 'No .codegraph/ or graphify-out/ index (optional)')
  end

  it 'passes when every present index is newer than HEAD' do
    write_index('.codegraph/codegraph.db', head_epoch + 60)

    expect(result).to have_attributes(status: :pass, message: 'codegraph: fresh', fix: nil)
  end

  it 'warns with the re-index command for each stale index' do
    write_index('.codegraph/codegraph.db', head_epoch + 60)
    write_index('graphify-out/graph.json', head_epoch - 60)

    expect(result).to have_attributes(status: :warn, message: 'codegraph: fresh; graphify: older than HEAD',
                                      fix: 'Re-index with `graphify extract .`')
  end

  it 'passes with freshness unknown outside git' do
    allow(RailsAiBridge::Introspectors::IndexFreshness).to receive(:head_commit_epoch).with(root.to_s).and_return(nil)
    write_index('graphify-out/graph.json', head_epoch - 60)

    expect(result).to have_attributes(status: :pass, message: 'graphify: freshness unknown (no git HEAD)')
  end

  it 'skips gracefully in a real directory that is not a git repository' do
    allow(RailsAiBridge::Introspectors::IndexFreshness).to receive(:head_commit_epoch).and_call_original
    write_index('.codegraph/codegraph.db', head_epoch)

    expect(result.status).to eq(:pass)
  end
end
