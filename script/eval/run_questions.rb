# frozen_string_literal: true

# Asks the fixed question set (questions.yml) with and without generated context and
# scores answers by keyword match. Defaults to a dry run: prints prompts and expected
# answers, makes no network call and needs no credentials.
#
#   ruby script/eval/run_questions.rb                         # dry run (default)
#   ruby script/eval/run_questions.rb --only schema-tables
#   ruby script/eval/run_questions.rb --score answers.json    # score saved answers offline
#   ruby script/eval/run_questions.rb --live                  # PAID: calls the Claude API
#
# --live needs `gem install anthropic` (deliberately not in the Gemfile) and credentials
# (ANTHROPIC_API_KEY or `ant auth login`). It asks every question twice: once with no
# context, once with the context file (default: examples/demo_app/CLAUDE.md).

require 'json'
require 'optparse'
require 'yaml'

module Eval
  class RunQuestions
    ROOT = File.expand_path('../..', __dir__)
    MODEL = 'claude-opus-5-5'
    SYSTEM = 'You answer questions about one Rails application. Answer in at most three sentences. ' \
             'If you cannot know the answer from what you were given, say so instead of guessing.'

    attr_reader :questions

    def initialize(questions_path:, context_path:, only: nil)
      data = YAML.safe_load_file(questions_path)
      @questions = data.fetch('questions')
      @questions = @questions.select { |q| only.include?(q['id']) } if only
      @context_path = context_path
    end

    # True when +answer+ contains every must_include term and no must_not_include term.
    # A must_include entry that is itself a list passes when any of its terms is present.
    def self.pass?(question, answer)
      text = answer.to_s
      Array(question['must_include']).all? { |terms| Array(terms).any? { |term| term_re(term).match?(text) } } &&
        Array(question['must_not_include']).none? { |term| term_re(term).match?(text) }
    end

    def self.term_re(term)
      term = term.to_s
      left = term.match?(/\A\w/) ? '\b' : ''
      right = term.match?(/\w\z/) ? '\b' : ''
      Regexp.new("#{left}#{Regexp.escape(term)}#{right}", Regexp::IGNORECASE)
    end

    def prompt(question, with_context:)
      return question['question'] unless with_context

      "<app_context>\n#{File.read(@context_path)}\n</app_context>\n\n#{question['question']}"
    end

    def dry_run
      puts "# Dry run: #{questions.size} questions, no network calls"
      puts "# With-context prompts prepend #{@context_path} (#{File.size(@context_path)} bytes, ~#{File.size(@context_path) / 4} tokens approx)"
      puts "# Live model would be #{MODEL}; system prompt: #{SYSTEM}"
      questions.each do |q|
        puts "\n## #{q['id']} (#{q['category']})"
        puts "Prompt:   #{q['question']}"
        puts "Expected: #{q['expected']}"
        puts "Scoring:  must include #{Array(q['must_include']).inspect}; must not include #{Array(q['must_not_include']).inspect}"
        puts "Source:   #{q['source']}"
      end
    end

    # answers: { "id" => { "without" => "...", "with" => "..." } }
    def score(answers)
      rows = questions.map do |q|
        pair = answers.fetch(q['id'], {})
        [q['id'], pair.key?('without') && self.class.pass?(q, pair['without']), pair.key?('with') && self.class.pass?(q, pair['with'])]
      end
      puts '| question | without context | with context |'
      puts '|---|---|---|'
      rows.each { |id, without, with| puts "| #{id} | #{without ? 'pass' : 'fail'} | #{with ? 'pass' : 'fail'} |" }
      puts "| **total** | #{rows.count { |r| r[1] }}/#{rows.size} | #{rows.count { |r| r[2] }}/#{rows.size} |"
    end

    def live(answers_out)
      begin
        require 'anthropic'
      rescue LoadError
        abort 'the anthropic gem is not installed: gem install anthropic'
      end
      # Fail before the first paid call, not halfway through.
      abort "context file not found: #{@context_path}" unless File.file?(@context_path)
      client = Anthropic::Client.new
      answers = {}
      questions.each do |q|
        warn "asking #{q['id']}"
        answers[q['id']] = { 'without' => ask(client, prompt(q, with_context: false)),
                             'with' => ask(client, prompt(q, with_context: true)) }
        # Written after every question so a mid-run failure keeps what was already paid for.
        File.write(answers_out, JSON.pretty_generate(answers))
      end
      warn "answers written to #{answers_out}"
      score(answers)
    end

    private

    def ask(client, text)
      message = client.messages.create(
        model: MODEL.to_sym,
        max_tokens: 16_000, # thinking is always on for this model and counts toward the cap
        system_: SYSTEM,
        messages: [{ role: 'user', content: text }]
      )
      # Without this a cut-off or refused reply looks like a wrong answer.
      warn "stop_reason: #{message.stop_reason}" unless message.stop_reason.to_s == 'end_turn'
      # A refusal or empty reply is scored as a fail.
      message.content.select { |block| block.type == :text }.map(&:text).join("\n")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = { mode: :dry_run, questions: File.join(__dir__, 'questions.yml'),
              context: File.join(Eval::RunQuestions::ROOT, 'examples/demo_app/CLAUDE.md'),
              answers_out: 'eval-answers.json', only: nil }
  OptionParser.new do |opts|
    opts.banner = 'usage: ruby script/eval/run_questions.rb [--dry-run | --score FILE | --live] [options]'
    opts.on('--dry-run', 'print prompts and expected answers (default)') { options[:mode] = :dry_run }
    opts.on('--score FILE', 'score a saved answers JSON offline') do |file|
      options[:mode] = :score
      options[:score_file] = file
    end
    opts.on('--live', "PAID: call #{Eval::RunQuestions::MODEL} via the anthropic gem") { options[:mode] = :live }
    opts.on('--context FILE', 'context file for the with-context arm') { |file| options[:context] = File.expand_path(file) }
    opts.on('--answers-out FILE', 'where --live writes answers (default eval-answers.json)') { |file| options[:answers_out] = file }
    opts.on('--only LIST', Array, 'question ids to run') { |list| options[:only] = list }
  end.parse!

  runner = Eval::RunQuestions.new(questions_path: options[:questions], context_path: options[:context], only: options[:only])
  case options[:mode]
  when :dry_run then runner.dry_run
  when :score then runner.score(JSON.parse(File.read(options[:score_file])))
  when :live then runner.live(options[:answers_out])
  end
end
