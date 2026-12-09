# frozen_string_literal: true

# Synthetic scale check: generates throwaway combustion apps with N chained models and
# times cold introspection, to see whether rubydex model enrichment grows faster than linear.
#
#   ruby script/eval/scale.rb                       # sizes 50,100,200; this checkout's gem
#   ruby script/eval/scale.rb --sizes 50,200 --gem /path/to/v5.5.0 --runs 3
#
# Apps are written to a temp dir and deleted (pass --keep DIR to keep them).

require 'fileutils'
require 'open3'
require 'optparse'
require 'json'
require 'tmpdir'
require_relative 'measure'

module Eval
  class Scale
    def self.write_app(dir, count)
      FileUtils.mkdir_p(%w[app/models config db].map { |sub| File.join(dir, sub) })
      File.write(File.join(dir, 'config/database.yml'), "test:\n  adapter: sqlite3\n  database: \":memory:\"\n")
      File.write(File.join(dir, 'config/routes.rb'), "Rails.application.routes.draw do\nend\n")
      File.write(File.join(dir, 'app/models/application_record.rb'),
                 "class ApplicationRecord < ActiveRecord::Base\n  self.abstract_class = true\nend\n")
      schema = ["ActiveRecord::Schema[7.1].define(version: 1) do\n"]
      (1..count).each do |i|
        name = format('entity%03d', i)
        schema << "  create_table :#{name}s do |t|\n    t.string :name, null: false\n    t.integer :status, default: 0\n"
        schema << "    t.references :#{format('entity%03d', i - 1)}, foreign_key: false\n" if i > 1
        schema << "    t.timestamps\n  end\n"
        File.write(File.join(dir, "app/models/#{name}.rb"), model_source(i, count))
      end
      schema << "end\n"
      File.write(File.join(dir, 'db/schema.rb'), schema.join)
    end

    def self.model_source(index, count)
      klass = format('Entity%03d', index)
      body = ["class #{klass} < ApplicationRecord"]
      body << "  belongs_to :#{format('entity%03d', index - 1)}, optional: true" if index > 1
      body << "  has_many :#{format('entity%03d', index + 1)}s, dependent: :destroy" if index < count
      body << '  enum :status, { draft: 0, active: 1 }'
      body << '  validates :name, presence: true'
      body << '  scope :recent, -> { order(created_at: :desc) }'
      body << '  before_save :normalize_name'
      body << ''
      body << '  def normalize_name = self.name = name.to_s.strip'
      body << 'end'
      "#{body.join("\n")}\n"
    end

    def initialize(sizes:, gem:, runs:, keep:)
      @sizes = sizes
      @gem = File.expand_path(gem)
      @runs = runs
      @keep = keep
    end

    # [label, preset, rubydex, only]
    CELLS = [
      ['`models` only, rubydex on', 'standard', 'on', 'models'],
      ['`models` only, rubydex off', 'standard', 'off', 'models'],
      ['full `:standard` introspect, rubydex on', 'standard', 'on', '']
    ].freeze

    def run
      base = @keep || Dir.mktmpdir('rab-scale-')
      rows = @sizes.map do |count|
        dir = File.join(base, "app#{count}")
        abort "#{dir} already exists; pick an empty --keep directory" if @keep && File.exist?(dir)
        self.class.write_app(dir, count)
        [count, CELLS.map { |cell| median(dir, *cell.drop(1)) }]
      ensure
        FileUtils.rm_rf(dir) unless @keep
      end
      FileUtils.rm_rf(base) unless @keep
      table(rows)
    end

    private

    def median(dir, preset, rubydex, only)
      env = { 'BUNDLE_GEMFILE' => File.join(Measure::ROOT, 'Gemfile'), 'RAILS_ENV' => 'test' }
      times = Array.new(@runs) do
        # Fresh copy per process so no run sees files (logs, indexes) left by an earlier one.
        out, err, status = Dir.mktmpdir('rab-scale-run-') do |tmp|
          copy = File.join(tmp, File.basename(dir))
          FileUtils.cp_r(dir, copy)
          Open3.capture3(env, RbConfig.ruby, Measure::CHILD, 'introspect', 'combustion', copy, preset,
                         File.join(@gem, 'lib'), rubydex, only)
        end
        line = out.lines.grep(/\AEVAL_JSON /).last
        abort "scale child failed:\n#{err.lines.last(15).join}" unless status.success? && line
        result = JSON.parse(line.delete_prefix('EVAL_JSON '))
        abort 'rubydex requested (on) but RubydexAdapter is unavailable' if rubydex == 'on' && !result['rubydex_available']
        expected = File.basename(dir).delete_prefix('app').to_i
        abort "introspected #{result['model_count']} models, expected #{expected}" unless result['model_count'] == expected
        result['seconds']
      end.sort
      Measure.median(times)
    end

    def table(rows)
      lines = ["| models | #{CELLS.map(&:first).join(' | ')} | rubydex share of `models` (on - off) |"]
      lines << "|---|#{'---|' * (CELLS.size + 1)}"
      rows.each do |count, (on, off, full)|
        cells = [on, off, full].map { |sec| format('%<s>.3f s (%<per>.2f ms/model)', s: sec, per: sec * 1000 / count) }
        lines << "| #{count} | #{cells.join(' | ')} | #{format('%.3f s', on - off)} |"
      end
      "#{lines.join("\n")}\n"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = { sizes: [50, 100, 200], gem: Eval::Measure::ROOT, runs: 3, keep: nil }
  OptionParser.new do |opts|
    opts.banner = 'usage: ruby script/eval/scale.rb [options]'
    opts.on('--sizes LIST', Array, 'model counts (default 50,100,200)') { |list| options[:sizes] = list.map(&:to_i) }
    opts.on('--gem DIR', 'gem checkout to measure (default: this checkout)') { |dir| options[:gem] = dir }
    opts.on('--runs N', Integer, 'fresh processes per cell (default 3)') { |n| options[:runs] = n }
    opts.on('--keep DIR', 'write apps here and keep them') { |dir| options[:keep] = File.expand_path(dir) }
  end.parse!
  abort '--runs must be at least 1' if options[:runs] < 1
  puts Eval::Scale.new(**options).run
end
