# frozen_string_literal: true

require 'spec_helper'

# #378: JSON contracts for the core tools. Text output stays the default and
# byte-identical; +format: "json"+ adds +structuredContent+ that conforms to
# {RailsAiBridge::Tools::OutputSchemas}.
RSpec.describe RailsAiBridge::Tools::OutputSchemas do
  around do |example|
    original = RailsAiBridge.configuration.preset
    RailsAiBridge.configuration.preset = :full
    RailsAiBridge::ContextProvider.reset!
    example.run
  ensure
    RailsAiBridge.configuration.preset = original
    RailsAiBridge::ContextProvider.reset!
  end

  core_calls = {
    RailsAiBridge::Tools::GetSchema => [{ detail: 'full' }, { table: 'users' }],
    RailsAiBridge::Tools::GetModelDetails => [{}, { detail: 'full' }, { model: 'User' }],
    RailsAiBridge::Tools::GetRoutes => [{}, { controller: 'users' }],
    RailsAiBridge::Tools::GetConfig => [{}]
  }

  core_calls.each do |tool, calls|
    describe tool.tool_name do
      calls.each do |args|
        it "returns schema-valid structuredContent for format: json #{args.inspect}" do
          response = tool.call(**args, format: 'json')

          expect(response.structured_content).to be_a(Hash)
          expect { described_class.validate!(tool.tool_name, response.structured_content) }.not_to raise_error
          expect(JSON.parse(response.content.first[:text])).to eq(response.structured_content)
        end

        it "adds no structuredContent to the default text answer #{args.inspect}" do
          response = tool.call(**args)

          expect(response.structured_content).to be_nil
          expect(response.to_h).not_to have_key(:structuredContent)
        end
      end

      it 'has a schema registered under its tool name' do
        expect(described_class.for(tool.tool_name)).to be_a(Hash)
      end

      it 'does not declare outputSchema in tools/list (TS clients would then require structuredContent on every call)' do
        expect(tool.to_h).not_to have_key(:outputSchema)
      end
    end
  end

  it 'leaves the schema listing text-only when detail is not full (existing behavior)' do
    response = RailsAiBridge::Tools::GetSchema.call(format: 'json')

    expect(response.structured_content).to be_nil
  end

  it 'rejects a payload that breaks the contract' do
    expect { described_class.validate!('rails_get_routes', { 'controllers' => {} }) }
      .to raise_error(MCP::Tool::OutputSchema::ValidationError)
  end

  it 'returns nil for tools without a JSON contract' do
    expect(described_class.for('rails_get_gems')).to be_nil
  end

  it 'omits structuredContent when the JSON exceeds max_tool_response_chars' do
    allow(RailsAiBridge.configuration).to receive(:max_tool_response_chars).and_return(200)

    response = RailsAiBridge::Tools::GetRoutes.call(format: 'json')

    expect(response.content.first[:text]).to include('Response truncated')
    expect(response.structured_content).to be_nil
  end

  it 'attaches valid structuredContent when the JSON fits under the cap' do
    response = RailsAiBridge::Tools::GetRoutes.call(format: 'json')

    expect { described_class.validate!('rails_get_routes', response.structured_content) }.not_to raise_error
  end
end
