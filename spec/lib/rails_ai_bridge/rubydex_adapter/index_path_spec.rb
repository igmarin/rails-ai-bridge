# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe RailsAiBridge::RubydexAdapter.const_get(:IndexPath) do
  let(:temp) { File.realpath(Dir.mktmpdir) }
  let(:root) { File.join(temp, 'root') }

  before { FileUtils.mkdir_p(File.join(root, 'tmp')) }

  after { FileUtils.remove_entry(temp) }

  describe '.sanitize' do
    it 'returns nil for nil input' do
      expect(described_class.sanitize(root, nil)).to be_nil
    end

    it 'returns the absolute path for a path inside the root' do
      expect(described_class.sanitize(root, 'tmp/rubydex')).to eq(File.join(root, 'tmp/rubydex'))
    end

    it 'accepts the root itself' do
      expect(described_class.sanitize(root, '.')).to eq(root)
    end

    it 'returns nil for path traversal outside the root' do
      expect(described_class.sanitize(root, '../outside_dir')).to be_nil
      expect(described_class.sanitize(root, 'tmp/../../etc/passwd')).to be_nil
    end

    it 'returns nil for a symlink inside the root pointing outside' do
      outside = File.join(temp, 'outside')
      FileUtils.mkdir_p(outside)
      File.symlink(outside, File.join(root, 'symlinked'))

      expect(described_class.sanitize(root, 'symlinked')).to be_nil
    end

    it 'returns nil for a sibling directory sharing the root as a prefix' do
      FileUtils.mkdir_p(File.join(temp, 'root-evil'))

      expect(described_class.sanitize(root, File.join(temp, 'root-evil'))).to be_nil
    end
  end
end
