# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe RailsAiBridge::Serializers::RuleFileWriter do
  let(:root) { Dir.mktmpdir('rule-file-writer') }
  let(:dir) { File.join(root, 'nested', 'rules') }
  let(:path) { File.join(dir, 'a.md') }
  let(:writer) { described_class.new(dir) }

  after { FileUtils.rm_rf(root) }

  it 'creates the missing directory and writes a new file' do
    result = writer.call('a.md' => 'hello')
    expect(result).to eq(written: [path], skipped: [])
    expect(File.read(path)).to eq('hello')
  end

  it 'skips a file whose content is unchanged without rewriting it' do
    writer.call('a.md' => 'hello')
    allow(File).to receive(:write).and_call_original
    result = writer.call('a.md' => 'hello')
    expect(result).to eq(written: [], skipped: [path])
    expect(File).not_to have_received(:write)
  end

  it 'overwrites a file whose content changed' do
    writer.call('a.md' => 'old')
    expect(writer.call('a.md' => 'new')).to eq(written: [path], skipped: [])
    expect(File.read(path)).to eq('new')
  end

  it 'ignores entries with nil content' do
    expect(writer.call('a.md' => nil)).to eq(written: [], skipped: [])
    expect(File.exist?(path)).to be(false)
  end
end
