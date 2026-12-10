# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe RailsAiBridge::Tools::ReadLogs::LogLocator do
  # realpath: macOS tmpdirs sit behind the /var -> /private/var symlink.
  let(:root) { File.realpath(Dir.mktmpdir('log-locator')) }
  let(:log_dir) { File.join(root, 'log') }
  let(:opened) { [] }

  def locate(file)
    result = described_class.new(file, root).locate
    opened << result.first if result.first
    result
  end

  before do
    FileUtils.mkdir_p(log_dir)
    File.write(File.join(log_dir, 'app.log'), "line one\n")
    File.write(File.join(root, 'secret.txt'), 'secret')
  end

  after do
    opened.each(&:close)
    FileUtils.rm_rf(root)
  end

  it 'rejects an empty file name' do
    expect(locate('')).to eq([nil, described_class::EMPTY_FILE_ERROR])
  end

  it 'rejects a whitespace-only file name' do
    expect(locate('   ')).to eq([nil, described_class::EMPTY_FILE_ERROR])
  end

  it 'opens a file inside the log directory' do
    io, error = locate('app.log')
    expect(error).to be_nil
    expect(io).to be_a(File)
    expect(io.read).to eq("line one\n")
  end

  it 'refuses a relative path that climbs out of the log directory' do
    expect(locate('../secret.txt')).to eq([nil, 'error: path not allowed: ../secret.txt'])
  end

  it 'refuses an absolute path outside the log directory' do
    _io, error = locate(File.join(root, 'secret.txt'))
    expect(error).to start_with('error: path not allowed:')
  end

  it 'refuses a sibling directory that shares the log directory prefix' do
    FileUtils.mkdir_p(File.join(root, 'log_evil'))
    File.write(File.join(root, 'log_evil', 'x.log'), 'evil')
    expect(locate('../log_evil/x.log')).to eq([nil, 'error: path not allowed: ../log_evil/x.log'])
  end

  it 'refuses a symlink inside the log directory that points outside it' do
    File.symlink(File.join(root, 'secret.txt'), File.join(log_dir, 'link.log'))
    expect(locate('link.log')).to eq([nil, 'error: path not allowed: link.log'])
  end

  it 'reports a missing file inside the log directory' do
    expect(locate('missing.log')).to eq([nil, 'error: log file not found: missing.log'])
  end

  it 'reports not found when the log directory does not exist' do
    FileUtils.rm_rf(log_dir)
    expect(locate('app.log')).to eq([nil, 'error: log file not found: app.log'])
  end

  it 'sanitizes the file name in error messages' do
    expect(locate("a\nb.log")).to eq([nil, 'error: log file not found: a_b.log'])
  end

  it 'reports not found when the file disappears before it is opened' do
    allow(described_class).to receive(:open_file).and_raise(Errno::ENOENT)
    expect(locate('app.log')).to eq([nil, 'error: log file not found: app.log'])
  end
end
