# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Server do
  let(:app) { 'TestApp' }
  let(:server) { described_class.new(app, transport: RailsAiBridge::Server::STDIO_TRANSPORT) }
  let(:http_server) { described_class.new(app, transport: RailsAiBridge::Server::HTTP_TRANSPORT) }

  before do
    allow(RailsAiBridge).to receive(:configuration).and_return(
      double(
        server_name: 'Test Server',
        server_version: '1.0.0',
        additional_tools: [],
        http_bind: 'localhost',
        http_port: 3000,
        http_path: '/mcp',
        enable_data_tools: false,
        excluded_tools: [],
        mcp: double(tool_result_cache_ttl: 0)
      )
    )
    allow(RailsAiBridge::Resources).to receive_messages(build_resources: [], build_templates: [])
    allow(RailsAiBridge::Resources).to receive(:register)
    allow(RailsAiBridge).to receive(:validate_http_mcp_server_in_production!)
  end

  describe '.initialize' do
    it 'sets app and transport_type' do
      expect(server.app).to eq(app)
      expect(server.transport_type).to eq(RailsAiBridge::Server::STDIO_TRANSPORT)
    end

    it 'defaults transport to :stdio' do
      default_server = described_class.new(app)
      expect(default_server.transport_type).to eq(RailsAiBridge::Server::STDIO_TRANSPORT)
    end
  end

  describe 'TOOLS constant' do
    it 'includes all 22 built-in tools' do
      expect(RailsAiBridge::Server::TOOLS.length).to eq(22)
    end

    it 'includes the registry tool classes' do
      expect(RailsAiBridge::Server::TOOLS).to include(RailsAiBridge::Tools::ListRegistry)
      expect(RailsAiBridge::Server::TOOLS).to include(RailsAiBridge::Tools::ResolveSkill)
      expect(RailsAiBridge::Server::TOOLS).to include(RailsAiBridge::Tools::UseSkill)
      expect(RailsAiBridge::Server::TOOLS).to include(RailsAiBridge::Tools::UseAgent)
      expect(RailsAiBridge::Server::TOOLS).to include(RailsAiBridge::Tools::GetContext)
    end
  end

  describe 'data tool opt-in (rails_query, rails_read_logs)' do
    it 'excludes data-access tools from tool_classes by default' do
      names = server.tool_classes.map(&:tool_name)

      expect(names).not_to include('rails_query')
      expect(names).not_to include('rails_read_logs')
    end

    it 'registers data-access tools when enable_data_tools is true' do
      allow(RailsAiBridge.configuration).to receive(:enable_data_tools).and_return(true)

      names = server.tool_classes.map(&:tool_name)

      expect(names).to include('rails_query', 'rails_read_logs')
    end

    it 'keeps the data-access tools in the TOOLS constant for opt-in registration' do
      expect(RailsAiBridge::Server::DATA_TOOLS).to contain_exactly(
        RailsAiBridge::Tools::Query, RailsAiBridge::Tools::ReadLogs
      )
    end
  end

  describe 'excluded_tools (#338)' do
    it 'does not register tools named in excluded_tools' do
      allow(RailsAiBridge.configuration).to receive(:excluded_tools).and_return(['rails_get_view', :rails_get_stimulus])

      names = server.tool_classes.map(&:tool_name)

      expect(names).not_to include('rails_get_view', 'rails_get_stimulus')
      expect(names).to include('rails_get_schema')
    end

    it 'accepts a gated data tool name without raising' do
      allow(RailsAiBridge.configuration).to receive_messages(excluded_tools: ['rails_query'], enable_data_tools: true)

      expect(server.tool_classes.map(&:tool_name)).not_to include('rails_query')
    end

    it 'raises a ConfigurationError with a did-you-mean suggestion for unknown names' do
      allow(RailsAiBridge.configuration).to receive(:excluded_tools).and_return(['rails_get_veiw'])

      expect { server.build }.to raise_error(
        RailsAiBridge::ConfigurationError,
        /excluded_tools names unknown tool\(s\): "rails_get_veiw" \(did you mean "rails_get_view"\?\)/
      )
    end

    it 'lists the built-in tool names when nothing is close' do
      allow(RailsAiBridge.configuration).to receive(:excluded_tools).and_return(['zzz'])

      expect { server.tool_classes }.to raise_error(RailsAiBridge::ConfigurationError, /"zzz"\. Built-in tools: .*rails_get_schema/)
    end
  end

  describe '#tool_classes' do
    it 'returns built-in tools plus additional tools' do
      additional_tools = [double(tool_name: 'custom_tool')]
      allow(RailsAiBridge.configuration).to receive(:additional_tools).and_return(additional_tools)

      tool_classes = server.tool_classes

      expect(tool_classes).to include(*(RailsAiBridge::Server::TOOLS - RailsAiBridge::Server::DATA_TOOLS))
      expect(tool_classes).to include(*additional_tools)
    end

    it 'returns only built-in tools when no additional tools' do
      allow(RailsAiBridge.configuration).to receive(:additional_tools).and_return([])

      tool_classes = server.tool_classes

      expect(tool_classes).to eq(RailsAiBridge::Server::TOOLS - RailsAiBridge::Server::DATA_TOOLS)
    end

    it 'returns a wrapper for every built-in tool' do
      allow(RailsAiBridge.configuration).to receive(:additional_tools).and_return([])

      tool_classes = server.tool_classes

      expect(tool_classes.length).to eq(RailsAiBridge::Server::TOOLS.length - RailsAiBridge::Server::DATA_TOOLS.length)
      expect(tool_classes.map(&:tool_name)).to eq((RailsAiBridge::Server::TOOLS - RailsAiBridge::Server::DATA_TOOLS).map(&:tool_name))
    end

    it 'wraps every tool with Instrumentation::InstrumentedTool' do
      allow(RailsAiBridge.configuration).to receive(:additional_tools).and_return([])

      tool_classes = server.tool_classes

      expect(tool_classes).to all(be_a(RailsAiBridge::Instrumentation::InstrumentedTool))
    end

    it 'includes wrappers for the registry tools' do
      allow(RailsAiBridge.configuration).to receive(:additional_tools).and_return([])

      tool_names = server.tool_classes.map(&:tool_name)

      expect(tool_names).to include('rails_list_registry')
      expect(tool_names).to include('rails_resolve_skill')
      expect(tool_names).to include('rails_use_skill')
      expect(tool_names).to include('rails_use_agent')
    end

    context 'when caching is enabled' do
      before do
        allow(RailsAiBridge.configuration.mcp).to receive(:tool_result_cache_ttl).and_return(30)
      end

      it 'wraps every tool with Instrumentation::InstrumentedTool' do
        allow(RailsAiBridge.configuration).to receive(:additional_tools).and_return([])

        tool_classes = server.tool_classes

        expect(tool_classes).to all(be_a(RailsAiBridge::Instrumentation::InstrumentedTool))
      end

      it 'wraps the registry tools with ToolResultCache::CachedTool' do
        allow(RailsAiBridge.configuration).to receive(:additional_tools).and_return([])

        registry_names = %w[rails_list_registry rails_resolve_skill rails_use_skill rails_use_agent]
        registry_wrappers = server.tool_classes.select { |t| registry_names.include?(t.tool_name) }

        expect(registry_wrappers.length).to eq(4)
        expect(registry_wrappers.map(&:__getobj__)).to all(be_a(RailsAiBridge::ToolResultCache::CachedTool))
      end

      it 'wraps cacheable built-in tools with ToolResultCache::CachedTool' do
        allow(RailsAiBridge.configuration).to receive(:additional_tools).and_return([])

        inner = server.tool_classes.map(&:__getobj__)
        cacheable, excluded = inner.partition do |tool|
          tool.is_a?(RailsAiBridge::ToolResultCache::CachedTool)
        end

        # Non-cacheable tools (e.g. rails_get_provider_context) are not wrapped
        excluded.each { |tool| expect(tool).to be < RailsAiBridge::Tools::BaseTool }
        expect(cacheable).to all(be_a(RailsAiBridge::ToolResultCache::CachedTool))
        expect(excluded.map(&:tool_name)).to match_array(RailsAiBridge::ToolResultCache::NON_CACHEABLE.to_a)
      end
    end

    context 'when caching is disabled' do
      it 'does not wrap tools with ToolResultCache::CachedTool' do
        allow(RailsAiBridge.configuration).to receive(:additional_tools).and_return([])

        inner = server.tool_classes.map(&:__getobj__)

        expect(inner).to all(be_a(Class))
        expect(inner).to all(be < RailsAiBridge::Tools::BaseTool)
      end
    end
  end

  describe '#build' do
    it 'creates MCP server with configuration' do
      allow(MCP::Server).to receive(:new).and_return(double(register: nil))

      server.build

      expect(MCP::Server).to have_received(:new) do |**kwargs|
        expect(kwargs[:name]).to eq('Test Server')
        expect(kwargs[:version]).to eq('1.0.0')
        expect(kwargs[:tools].map(&:tool_name)).to eq(server.tool_classes.map(&:tool_name))
        expect(kwargs[:resources]).to eq([])
        expect(kwargs[:resource_templates]).to eq([])
      end
    end

    it 'registers resources with the server' do
      mcp_server = double
      allow(MCP::Server).to receive(:new).and_return(mcp_server)

      server.build

      expect(RailsAiBridge::Resources).to have_received(:register).with(mcp_server)
    end

    it 'returns the configured server' do
      mcp_server = double
      allow(MCP::Server).to receive(:new).and_return(mcp_server)

      result = server.build

      expect(result).to eq(mcp_server)
    end
  end

  describe '#start' do
    context 'with stdio transport' do
      it 'starts stdio transport' do
        mcp_server = double
        allow(server).to receive(:build).and_return(mcp_server)
        allow(server).to receive(:start_stdio)

        server.start

        expect(server).to have_received(:start_stdio).with(mcp_server)
      end
    end

    context 'with http transport' do
      it 'starts http transport' do
        mcp_server = double
        allow(http_server).to receive(:build).and_return(mcp_server)
        allow(http_server).to receive(:start_http)

        http_server.start

        expect(http_server).to have_received(:start_http).with(mcp_server)
      end
    end

    context 'with streamable_http transport' do
      let(:streamable_server) { described_class.new(app, transport: RailsAiBridge::Server::STREAMABLE_HTTP_TRANSPORT) }

      it 'starts http transport for streamable_http' do
        mcp_server = double
        allow(streamable_server).to receive(:build).and_return(mcp_server)
        allow(streamable_server).to receive(:start_http)

        streamable_server.start

        expect(streamable_server).to have_received(:start_http).with(mcp_server)
      end
    end

    context 'with unknown transport' do
      let(:invalid_server) { described_class.new(app, transport: :invalid) }

      it 'raises ConfigurationError' do
        expect do
          invalid_server.start
        end.to raise_error(RailsAiBridge::ConfigurationError, 'Unknown transport: invalid. Use :stdio, :http, or :streamable_http')
      end
    end
  end

  describe 'private methods (characterization)' do
    describe '#start_stdio' do
      it 'creates stdio transport and opens it' do
        mcp_server = double
        transport = double(open: true)
        allow(MCP::Server::Transports::StdioTransport).to receive(:new).with(mcp_server).and_return(transport)

        expect { server.send(:start_stdio, mcp_server) }.to output(/MCP server started \(stdio transport\)/).to_stderr
        expect(transport).to have_received(:open)
      end

      it 'logs available tools' do
        mcp_server = double
        transport = double(open: true)
        allow(MCP::Server::Transports::StdioTransport).to receive(:new).and_return(transport)
        allow(RailsAiBridge.configuration).to receive(:additional_tools).and_return([])

        expect { server.send(:start_stdio, mcp_server) }.to output(/Tools: rails_get_schema, rails_get_routes/).to_stderr
      end
    end

    describe '#start_http' do
      before do
        allow(http_server).to receive(:validate_http_server_in_production)
        allow(http_server).to receive_messages(create_http_transport: double, build_rack_app: double)
        allow(http_server).to receive(:log_http_startup)
        allow(http_server).to receive(:run_rack_server)
        allow(RailsAiBridge::Mcp::Authenticator).to receive(:any_configured?).and_return(true)
      end

      it 'validates HTTP server in production' do
        mcp_server = double
        http_server.send(:start_http, mcp_server)

        expect(http_server).to have_received(:validate_http_server_in_production)
      end

      it 'creates HTTP transport' do
        mcp_server = double
        http_server.send(:start_http, mcp_server)

        expect(http_server).to have_received(:create_http_transport).with(mcp_server)
      end

      it 'builds rack app' do
        mcp_server = double
        transport = double
        allow(http_server).to receive(:create_http_transport).and_return(transport)
        http_server.send(:start_http, mcp_server)

        expect(http_server).to have_received(:build_rack_app).with(transport, '/mcp')
      end

      it 'logs startup information' do
        mcp_server = double
        http_server.send(:start_http, mcp_server)

        expect(http_server).to have_received(:log_http_startup)
      end

      it 'runs rack server' do
        mcp_server = double
        transport = double
        rack_app = double
        allow(http_server).to receive_messages(create_http_transport: transport, build_rack_app: rack_app)
        http_server.send(:start_http, mcp_server)

        expect(http_server).to have_received(:run_rack_server).with(rack_app, RailsAiBridge.configuration)
      end

      it 'warns when HTTP MCP starts without authentication in non-production' do
        mcp_server = double
        allow(Rails.env).to receive(:production?).and_return(false)
        allow(RailsAiBridge::Mcp::Authenticator).to receive(:any_configured?).and_return(false)

        expect { http_server.send(:start_http, mcp_server) }.to output(/WARNING: HTTP MCP is running without authentication/).to_stderr
      end

      it 'does not warn when an auth strategy is configured' do
        mcp_server = double
        allow(Rails.env).to receive(:production?).and_return(false)
        allow(RailsAiBridge::Mcp::Authenticator).to receive(:any_configured?).and_return(true)

        expect { http_server.send(:start_http, mcp_server) }.not_to output.to_stderr
      end

      it 'does not warn in production' do
        mcp_server = double
        allow(Rails.env).to receive(:production?).and_return(true)
        allow(RailsAiBridge::Mcp::Authenticator).to receive(:any_configured?).and_return(false)

        expect { http_server.send(:start_http, mcp_server) }.not_to output.to_stderr
      end
    end

    describe '#run_rack_server' do
      let(:rack_app) { double('rack app') }
      let(:handler) { double('handler', run: true) }

      it 'runs the Rackup handler when rackup is available' do
        allow(http_server).to receive(:require).with('rackup').and_return(true)
        stub_const('Rackup::Handler', double(default: handler))

        http_server.send(:run_rack_server, rack_app, RailsAiBridge.configuration)

        expect(handler).to have_received(:run).with(rack_app, Host: 'localhost', Port: 3000)
      end

      it 'falls back to Rack::Handler when rackup is unavailable' do
        allow(http_server).to receive(:require).with('rackup').and_raise(LoadError)
        allow(http_server).to receive(:require).with('rack/handler').and_return(true)
        stub_const('Rack::Handler', double(default: handler))

        http_server.send(:run_rack_server, rack_app, RailsAiBridge.configuration)

        expect(handler).to have_received(:run).with(rack_app, Host: 'localhost', Port: 3000)
      end
    end

    describe '#build_rack_app' do
      it 'builds HttpTransportApp with transport and path' do
        transport = double
        path = '/mcp'
        app = double
        allow(RailsAiBridge::HttpTransportApp).to receive(:build).with(transport: transport, path: path).and_return(app)

        result = http_server.send(:build_rack_app, transport, path)

        expect(result).to eq(app)
        expect(RailsAiBridge::HttpTransportApp).to have_received(:build).with(transport: transport, path: path)
      end
    end
  end
end
