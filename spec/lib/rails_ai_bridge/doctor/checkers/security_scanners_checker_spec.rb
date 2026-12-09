# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe RailsAiBridge::Doctor::Checkers::SecurityScannersChecker do
  subject(:result) { described_class.new(app).call }

  let(:root) { Pathname.new(Dir.mktmpdir('doctor-scanners-')) }
  let(:app) { double('Rails::Application', root: root) }

  after { FileUtils.rm_rf(root) }

  def write_lockfile(*gems)
    specs = gems.map { |name| "    #{name} (1.0.0)\n" }.join
    File.write(root.join('Gemfile.lock'), <<~LOCK)
      GEM
        remote: https://rubygems.org/
        specs:
      #{specs}
      PLATFORMS
        ruby

      DEPENDENCIES
      #{gems.map { |name| "  #{name}\n" }.join}
      BUNDLED WITH
         2.5.0
    LOCK
  end

  it 'passes when brakeman and bundler-audit are both locked' do
    write_lockfile('rails', 'brakeman', 'bundler-audit')

    expect(result).to have_attributes(name: 'Security scanners', status: :pass,
                                      message: 'brakeman and bundler-audit in Gemfile.lock', fix: nil)
  end

  it 'warns with a one-line suggestion naming each missing scanner' do
    write_lockfile('rails', 'brakeman')

    expect(result.status).to eq(:warn)
    expect(result.message).to eq('Not in Gemfile.lock: bundler-audit')
    expect(result.fix).to include("`gem 'bundler-audit', require: false`")
    expect(result.fix).not_to include('brakeman')
  end

  it 'warns about both when neither is locked' do
    write_lockfile('rails')

    expect(result.message).to eq('Not in Gemfile.lock: brakeman, bundler-audit')
  end

  it 'warns without raising when Gemfile.lock is missing' do
    expect(result.status).to eq(:warn)
    expect(result.message).to start_with('Could not read Gemfile.lock')
  end

  it 'never runs a scanner or touches the network' do
    write_lockfile('brakeman', 'bundler-audit')
    allow(Open3).to receive(:capture3)
    allow(Kernel).to receive(:system)

    result

    expect(Open3).not_to have_received(:capture3)
    expect(Kernel).not_to have_received(:system)
  end
end
