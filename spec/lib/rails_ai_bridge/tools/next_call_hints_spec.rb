# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Tools::NextCallHints do
  around do |example|
    original = RailsAiBridge.configuration.next_call_hints
    example.run
  ensure
    RailsAiBridge.configuration.next_call_hints = original
  end

  let(:tool_class) do
    Class.new(RailsAiBridge::Tools::BaseTool) { tool_name 'rails_get_schema' }
  end

  def text_of(response)
    response.content.first[:text]
  end

  it 'leaves tool output byte-identical by default' do
    expect(text_of(tool_class.text_response('body'))).to eq('body')
  end

  it 'appends one hint line naming the follow-up tool when enabled' do
    RailsAiBridge.configuration.next_call_hints = true

    expect(text_of(tool_class.text_response('body')))
      .to eq("body\n\n_Next call: `rails_get_model_details` for associations, validations and scopes for a table's model._")
  end

  it 'adds nothing for a tool without a mapped hint' do
    RailsAiBridge.configuration.next_call_hints = true
    unmapped = Class.new(RailsAiBridge::Tools::BaseTool) { tool_name 'rails_use_agent' }

    expect(text_of(unmapped.text_response('body'))).to eq('body')
  end

  it 'only suggests tools the server registers' do
    registered = RailsAiBridge::Server::TOOLS.map(&:tool_name)

    expect(described_class::MAP.keys - registered).to be_empty
    expect(described_class::MAP.values.map(&:first) - registered).to be_empty
  end
end
