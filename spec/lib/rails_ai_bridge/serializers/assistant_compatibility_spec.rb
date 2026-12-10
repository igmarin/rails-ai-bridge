# frozen_string_literal: true

require 'spec_helper'
require 'yaml'

# Checks the committed golden trees against the file contracts in docs/assistant-compatibility.md:
# OpenCode reads AGENTS.md [20]; VS Code / Copilot read .github/copilot-instructions.md and
# .github/instructions/*.instructions.md scoped by `applyTo` frontmatter [8][10].
# context_layout_golden_spec.rb keeps these trees equal to live serializer output.
RSpec.describe 'assistant compatibility of generated files' do
  %w[per_assistant agents_md].each do |layout|
    context "with the #{layout} layout" do
      let(:root) { File.expand_path("../../../fixtures/golden/#{layout}", __dir__) }

      it 'writes a full AGENTS.md for OpenCode, not an @import pointer' do
        content = File.read(File.join(root, 'AGENTS.md')).lines.map(&:strip).reject { |l| l.empty? || l.start_with?('<!--') }
        expect(content.size).to be > 1
        expect(content).to all(satisfy { |line| !line.start_with?('@') })
      end

      it 'writes .github/copilot-instructions.md for VS Code / Copilot' do
        expect(File.read(File.join(root, '.github/copilot-instructions.md'))).not_to be_empty
      end

      it 'scopes every .github/instructions file with leading applyTo frontmatter' do
        files = Dir.glob(File.join(root, '.github/instructions/*'), File::FNM_DOTMATCH).reject { |f| File.directory?(f) }
        expect(files).not_to be_empty
        files.each do |file|
          expect(File.basename(file)).to end_with('.instructions.md')
          frontmatter = File.read(file)[/\A---\n(.*?)\n---\n/m, 1]
          expect(frontmatter && YAML.safe_load(frontmatter)['applyTo'].to_s).to be_present, file
        end
      end
    end
  end
end
