# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Mcp::CacheRateLimiter do
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }

  describe '#allow?' do
    it 'allows requests under the limit' do
      limiter = described_class.new(max_requests: 3, window_seconds: 60, cache: cache)

      3.times do
        expect(limiter.allow?('1.2.3.4')).to be true
      end
    end

    it 'denies when the limit is reached within the window' do
      limiter = described_class.new(max_requests: 2, window_seconds: 60, cache: cache)

      expect(limiter.allow?('1.2.3.4')).to be true
      expect(limiter.allow?('1.2.3.4')).to be true
      expect(limiter.allow?('1.2.3.4')).to be false
    end

    it 'tracks keys independently per IP' do
      limiter = described_class.new(max_requests: 1, window_seconds: 60, cache: cache)

      expect(limiter.allow?('10.0.0.1')).to be true
      expect(limiter.allow?('10.0.0.2')).to be true
    end

    it 'resets the counter after the cache entry expires' do
      limiter = described_class.new(max_requests: 1, window_seconds: 60, cache: cache)

      expect(limiter.allow?('1.2.3.4')).to be true
      expect(limiter.allow?('1.2.3.4')).to be false

      cache.delete('rab:rl:1.2.3.4')

      expect(limiter.allow?('1.2.3.4')).to be true
    end

    it 'uses the configured key prefix' do
      limiter = described_class.new(max_requests: 1, window_seconds: 60, cache: cache, key_prefix: 'custom')

      limiter.allow?('1.2.3.4')

      expect(cache.exist?('custom:1.2.3.4')).to be true
    end

    describe 'key prefix from configuration' do
      around do |example|
        original = RailsAiBridge.configuration.mcp.rate_limiter_key_prefix
        begin
          example.run
        ensure
          RailsAiBridge.configuration.mcp.rate_limiter_key_prefix = original
        end
      end

      it 'uses config.mcp.rate_limiter_key_prefix when key_prefix is omitted' do
        RailsAiBridge.configuration.mcp.rate_limiter_key_prefix = 'my:prefix'
        limiter = described_class.new(max_requests: 1, window_seconds: 60, cache: cache)

        limiter.allow?('1.2.3.4')

        expect(cache.exist?('my:prefix:1.2.3.4')).to be true
      end

      it 'prefers an explicit key_prefix over the configured one' do
        RailsAiBridge.configuration.mcp.rate_limiter_key_prefix = 'my:prefix'
        limiter = described_class.new(max_requests: 1, window_seconds: 60, cache: cache, key_prefix: 'explicit')

        limiter.allow?('1.2.3.4')

        expect(cache.exist?('explicit:1.2.3.4')).to be true
        expect(cache.exist?('my:prefix:1.2.3.4')).to be false
      end

      it 'falls back to rab:rl when the configured prefix is nil' do
        RailsAiBridge.configuration.mcp.rate_limiter_key_prefix = nil
        limiter = described_class.new(max_requests: 1, window_seconds: 60, cache: cache)

        limiter.allow?('1.2.3.4')

        expect(cache.exist?('rab:rl:1.2.3.4')).to be true
      end
    end

    it 'uses unknown bucket for blank IP' do
      limiter = described_class.new(max_requests: 1, window_seconds: 60, cache: cache)

      expect(limiter.allow?('')).to be true
      expect(limiter.allow?(nil)).to be false
    end

    it 'falls back to read/write when the cache does not support increment' do
      store = double('cache')
      allow(store).to receive(:respond_to?).with(:increment).and_return(false)
      allow(store).to receive(:write)
      allow(store).to receive(:read).and_return(0, 1)

      limiter = described_class.new(max_requests: 2, window_seconds: 60, cache: store)

      expect(limiter.allow?('1.2.3.4')).to be true
      expect(store).to have_received(:write).with('rab:rl:1.2.3.4', 1, expires_in: 60)
    end

    it 'allows all requests when no cache is available' do
      allow(Rails).to receive(:cache).and_return(nil)
      limiter = described_class.new(max_requests: 1, window_seconds: 60, cache: nil)

      expect(limiter.allow?('1.2.3.4')).to be true
      expect(limiter.allow?('1.2.3.4')).to be true
    end

    it 'falls back to write+increment when store.increment returns nil' do
      store = double('cache')
      allow(store).to receive(:respond_to?).with(:increment).and_return(true)
      # First increment returns nil, triggering fallback_increment
      allow(store).to receive(:increment).with('rab:rl:1.2.3.4', 1, expires_in: 60).and_return(nil)
      # fallback_increment path: write then increment
      allow(store).to receive(:write).with('rab:rl:1.2.3.4', 0, expires_in: 60, unless_exist: true)
      allow(store).to receive(:increment).with('rab:rl:1.2.3.4', 1).and_return(1)

      limiter = described_class.new(max_requests: 2, window_seconds: 60, cache: store)

      expect(limiter.allow?('1.2.3.4')).to be true
      expect(store).to have_received(:write).with('rab:rl:1.2.3.4', 0, expires_in: 60, unless_exist: true)
      expect(store).to have_received(:increment).with('rab:rl:1.2.3.4', 1)
    end

    it 'fails open and logs a warning when fallback_increment itself raises' do
      store = double('cache')
      allow(store).to receive(:respond_to?).with(:increment).and_return(true)
      allow(store).to receive(:increment).with('rab:rl:1.2.3.4', 1, expires_in: 60).and_raise(StandardError, 'redis down')
      allow(store).to receive(:write).and_raise(StandardError, 'redis down')
      logger = instance_double(ActiveSupport::Logger)
      allow(logger).to receive(:warn)
      allow(Rails).to receive(:logger).and_return(logger)

      limiter = described_class.new(max_requests: 2, window_seconds: 60, cache: store)

      # When both increment and fallback fail, the request is still allowed
      # (fail open), but the degradation is logged — never silent.
      expect(limiter.allow?('1.2.3.4')).to be true
      expect(logger).to have_received(:warn).with(
        /CacheRateLimiter degraded.*failing open for key rab:rl:1\.2\.3\.4/
      )
    end

    it 'redacts credentials in the logged error and still fails open when the logger raises' do
      store = double('cache')
      allow(store).to receive(:respond_to?).with(:increment).and_return(true)
      allow(store).to receive(:increment).and_raise(StandardError, 'cannot reach redis://user:s3cret@cache:6379')
      allow(store).to receive(:write).and_raise(StandardError, 'cannot reach redis://user:s3cret@cache:6379')
      logger = instance_double(ActiveSupport::Logger)
      allow(logger).to receive(:warn)
      allow(Rails).to receive(:logger).and_return(logger)
      limiter = described_class.new(max_requests: 2, window_seconds: 60, cache: store)

      expect(limiter.allow?('1.2.3.4')).to be true
      expect(logger).to have_received(:warn).with(satisfy { |line| line.exclude?('s3cret') })

      allow(logger).to receive(:warn).and_raise(IOError, 'log device closed')
      expect(limiter.allow?('1.2.3.4')).to be true
    end

    it 'does not log when the fallback path recovers from a raising increment' do
      store = double('cache')
      allow(store).to receive(:respond_to?).with(:increment).and_return(true)
      allow(store).to receive(:increment).with('rab:rl:1.2.3.4', 1, expires_in: 60).and_raise(StandardError, 'redis down')
      allow(store).to receive(:write)
      allow(store).to receive(:increment).with('rab:rl:1.2.3.4', 1).and_return(1)
      logger = instance_double(ActiveSupport::Logger)
      allow(logger).to receive(:warn)
      allow(Rails).to receive(:logger).and_return(logger)

      limiter = described_class.new(max_requests: 2, window_seconds: 60, cache: store)

      # Counting still worked via the fallback, so nothing is degraded.
      expect(limiter.allow?('1.2.3.4')).to be true
      expect(logger).not_to have_received(:warn)
    end
  end
end
