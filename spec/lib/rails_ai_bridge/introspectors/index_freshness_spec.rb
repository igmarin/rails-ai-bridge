# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe RailsAiBridge::Introspectors::IndexFreshness do
  subject(:freshness) { described_class.new(root) }

  let(:root) { Dir.mktmpdir('index-freshness-') }
  let(:head_epoch) { 1_700_000_000 }

  after { FileUtils.rm_rf(root) }

  def write_index(relative, epoch)
    full = File.join(root, relative)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, '{}')
    File.utime(epoch, epoch, full)
  end

  describe '.head_commit_epoch' do
    it 'returns nil outside a git repository' do
      expect(described_class.head_commit_epoch(root)).to be_nil
    end

    it 'returns nil when git is not installed' do
      allow(Open3).to receive(:capture3).and_raise(Errno::ENOENT)
      expect(described_class.head_commit_epoch(root)).to be_nil
    end

    it 'parses the commit time from git log' do
      status = instance_double(Process::Status, success?: true)
      allow(Open3).to receive(:capture3).with('git', 'log', '-1', '--format=%ct', chdir: root)
                                        .and_return(["1700000000\n", '', status])
      expect(described_class.head_commit_epoch(root)).to eq(head_epoch)
    end
  end

  describe '#status' do
    before { allow(described_class).to receive(:head_commit_epoch).with(root).and_return(head_epoch) }

    it 'is :absent when the index is missing' do
      expect(freshness.status(:graphify)).to eq(:absent)
    end

    it 'is :stale when the index is older than HEAD' do
      write_index('graphify-out/graph.json', head_epoch - 60)
      expect(freshness.status(:graphify)).to eq(:stale)
    end

    it 'is :fresh when the index is newer than HEAD' do
      write_index('.codegraph/codegraph.db', head_epoch + 60)
      expect(freshness.status(:codegraph)).to eq(:fresh)
    end

    it 'falls back to the .codegraph directory mtime when the db file is missing' do
      dir = File.join(root, '.codegraph')
      FileUtils.mkdir_p(dir)
      File.utime(head_epoch - 60, head_epoch - 60, dir)
      expect(freshness.status(:codegraph)).to eq(:stale)
    end

    it 'is :unknown outside git even when the index exists' do
      allow(described_class).to receive(:head_commit_epoch).with(root).and_return(nil)
      write_index('graphify-out/graph.json', head_epoch)
      expect(freshness.status(:graphify)).to eq(:unknown)
    end

    it 'runs git once per instance' do
      write_index('graphify-out/graph.json', head_epoch)
      write_index('.codegraph/codegraph.db', head_epoch)
      freshness.status(:graphify)
      freshness.status(:codegraph)
      expect(described_class).to have_received(:head_commit_epoch).once
    end
  end

  describe '.reindex_command' do
    it 'names the CLI commands documented in ExplainSymbol::SETUP_HINT' do
      expect(described_class.reindex_command(:codegraph)).to eq('codegraph index')
      expect(described_class.reindex_command(:graphify)).to eq('graphify extract .')
    end
  end
end
