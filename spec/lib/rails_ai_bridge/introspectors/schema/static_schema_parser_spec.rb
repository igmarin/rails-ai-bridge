# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::Schema::StaticSchemaParser do
  let(:config) { RailsAiBridge.configuration }

  def parse(content)
    described_class.new(content: content, config: config).call
  end

  # ---------------------------------------------------------------------------
  # Shape of the result
  # ---------------------------------------------------------------------------
  describe 'result shape' do
    let(:content) do
      <<~RUBY
        ActiveRecord::Schema[7.2].define(version: 2024_01_01_000000) do
          create_table "users", force: :cascade do |t|
            t.string "email", null: false
            t.integer "age"
          end
        end
      RUBY
    end

    it 'returns a Hash' do
      expect(parse(content)).to be_a(Hash)
    end

    it 'sets adapter to static_parse' do
      expect(parse(content)[:adapter]).to eq('static_parse')
    end

    it 'marks the parse as inferred source' do
      expect(parse(content)[:source]).to eq(:static)
    end

    it 'includes a note about the parse source' do
      expect(parse(content)[:note]).to include('schema.rb')
    end

    it 'total_tables equals the number of tables parsed' do
      result = parse(content)
      expect(result[:total_tables]).to eq(result[:tables].size)
    end
  end

  # ---------------------------------------------------------------------------
  # Table parsing
  # ---------------------------------------------------------------------------
  describe 'table parsing' do
    let(:content) do
      <<~RUBY
        ActiveRecord::Schema[7.2].define(version: 2024_01_01_000000) do
          create_table "users", force: :cascade do |t|
            t.string "email"
          end
          create_table "posts", force: :cascade do |t|
            t.string "title"
          end
        end
      RUBY
    end

    it 'captures each create_table as a table key' do
      expect(parse(content)[:tables].keys).to contain_exactly('users', 'posts')
    end

    it 'initialises each table with empty indexes and foreign_keys arrays' do
      result = parse(content)
      expect(result[:tables]['users'][:indexes]).to eq([])
      expect(result[:tables]['users'][:foreign_keys]).to eq([])
    end
  end

  # ---------------------------------------------------------------------------
  # Column parsing
  # ---------------------------------------------------------------------------
  describe 'column parsing' do
    let(:content) do
      <<~RUBY
        ActiveRecord::Schema[7.2].define(version: 2024_01_01_000000) do
          create_table "users", force: :cascade do |t|
            t.string  "email"
            t.integer "age"
            t.boolean "active"
          end
        end
      RUBY
    end

    it 'captures column names' do
      columns = parse(content)[:tables]['users'][:columns]
      expect(columns.pluck(:name)).to contain_exactly('email', 'age', 'active')
    end

    it 'captures column types' do
      columns = parse(content)[:tables]['users'][:columns]
      email_col = columns.find { |c| c[:name] == 'email' }
      expect(email_col[:type]).to eq('string')
    end

    it 'does not capture columns outside a table block' do
      content = "t.string \"orphan\"\n"
      expect(parse(content)[:tables]).to be_empty
    end
  end

  # ---------------------------------------------------------------------------
  # Index parsing
  # ---------------------------------------------------------------------------
  describe 'index parsing' do
    let(:content) do
      <<~RUBY
        ActiveRecord::Schema[7.2].define(version: 2024_01_01_000000) do
          create_table "users", force: :cascade do |t|
            t.string "email"
          end
          add_index "users", "email", unique: true
          add_index "users", ["email"]
        end
      RUBY
    end

    it 'adds an index entry to the matching table' do
      indexes = parse(content)[:tables]['users'][:indexes]
      expect(indexes.size).to eq(2)
    end

    it 'records the column name on each index entry' do
      indexes = parse(content)[:tables]['users'][:indexes]
      expect(indexes.pluck(:columns)).to all(eq(['email']))
    end

    it 'gives a bare add_index the live shape without a name' do
      indexes = parse(content)[:tables]['users'][:indexes]
      expect(indexes.last).to eq(columns: ['email'], unique: false)
    end

    it 'reads add_index options: name, all columns, unique and where' do
      content = <<~RUBY
        create_table "items", force: :cascade do |t|
          t.string "name"
        end
        add_index "items", ["name", "sku"], name: "legacy", unique: true, where: "(deleted_at IS NULL)"
      RUBY
      expect(parse(content)[:tables]['items'][:indexes]).to eq(
        [{ name: 'legacy', columns: %w[name sku], unique: true, where: '(deleted_at IS NULL)' }]
      )
    end

    it 'records an expression index with its expression as a String' do
      content = <<~RUBY
        create_table "items", force: :cascade do |t|
          t.string "name"
        end
        add_index "items", "lower((name)::text)", name: "idx_expr"
      RUBY
      expect(parse(content)[:tables]['items'][:indexes]).to eq(
        [{ name: 'idx_expr', columns: 'lower((name)::text)', unique: false }]
      )
    end

    it 'ignores add_index for a table not in the schema' do
      content = "add_index \"unknown\", \"col\"\n"
      expect(parse(content)[:tables]).to be_empty
    end
  end

  describe 'invalid bytes' do
    let(:content) do
      "create_table \"users\", force: :cascade do |t|\n  t.string \"email\" # caf\xE9\nend\n".dup.force_encoding('UTF-8')
    end

    it 'uses a fixture that really carries an invalid byte' do
      expect(content.valid_encoding?).to be(false)
    end

    it 'still returns the tables and their columns' do
      result = parse(content)
      expect(result).not_to have_key(:error)
      expect(result[:tables]['users'][:columns].pluck(:name)).to eq(['email'])
    end
  end

  # ---------------------------------------------------------------------------
  # Inline index parsing (t.index inside create_table, Rails 5+ dumps)
  # ---------------------------------------------------------------------------
  describe 'inline index parsing' do
    let(:content) do
      <<~RUBY
        ActiveRecord::Schema[8.0].define(version: 2026_04_30_120000) do
          create_table "users", force: :cascade do |t|
            t.integer "account_id", null: false
            t.string "email", null: false
            t.datetime "created_at", null: false
            t.index ["account_id", "created_at"], name: "index_users_on_account_id_and_created_at"
            t.index ["email"], name: "index_users_on_email", unique: true
            t.index ["email"], name: "index_users_on_active_email", unique: true, where: "((\\"state\\")::text = 'activé'::text)"
            t.index "lower((email)::text)", name: "index_users_on_lower_email"
          end
          create_table "posts", force: :cascade do |t|
            t.string "title"
          end
        end
      RUBY
    end

    let(:indexes) { parse(content)[:tables]['users'][:indexes] }

    after { config.excluded_tables.clear }

    it 'adds each t.index to the enclosing table' do
      expect(indexes.pluck(:name)).to eq(
        %w[index_users_on_account_id_and_created_at index_users_on_email index_users_on_active_email
           index_users_on_lower_email]
      )
    end

    it 'records every column of a multi-column index' do
      expect(indexes.first[:columns]).to eq(%w[account_id created_at])
    end

    it 'records an expression index with its expression as a String' do
      expect(indexes.last).to eq(name: 'index_users_on_lower_email', columns: 'lower((email)::text)', unique: false)
    end

    it 'records uniqueness' do
      expect(indexes.pluck(:unique)).to eq([false, true, true, false])
    end

    it 'keeps the predicate of a partial index and omits it elsewhere' do
      expect(indexes.pluck(:where)).to eq([nil, nil, %q[(("state")::text = 'activé'::text)], nil])
      expect(indexes.first).not_to have_key(:where)
    end

    it 'reads options after a hash-valued option' do
      content = <<~RUBY
        create_table "items", force: :cascade do |t|
          t.index ["category_id", "name"], name: "idx_cat_name", order: { category_id: :asc, name: :desc }
          t.index ["title", "body"], name: "idx_u", unique: true, opclass: { title: :gin_trgm_ops, unique: :text_pattern_ops }
        end
      RUBY
      expect(parse(content)[:tables]['items'][:indexes]).to eq(
        [{ name: 'idx_cat_name', columns: %w[category_id name], unique: false },
         { name: 'idx_u', columns: %w[title body], unique: true }]
      )
    end

    it 'reads quoted column text with escaped quotes, backslashes and brackets' do
      content = <<~'RUBY'
        create_table "users", force: :cascade do |t|
          t.index "lower((\"Email\")::text)", name: "idx_quoted"
          t.index "replace(email, '\\', '')", name: "idx_backslash"
          t.index ["a]b"], name: "idx_bracket"
        end
        add_index "users", "lower((\"Email\")::text)", name: "idx_add_quoted"
      RUBY
      expect(parse(content)[:tables]['users'][:indexes]).to eq(
        [{ name: 'idx_quoted', columns: 'lower(("Email")::text)', unique: false },
         { name: 'idx_backslash', columns: "replace(email, '\\', '')", unique: false },
         { name: 'idx_bracket', columns: ['a]b'], unique: false },
         { name: 'idx_add_quoted', columns: 'lower(("Email")::text)', unique: false }]
      )
    end

    it 'decodes escapes in a where predicate' do
      content = <<~'RUBY'
        create_table "users", force: :cascade do |t|
          t.string "email"
          t.index ["email"], name: "index_users_on_email_set", where: "email\tIS NOT NULL AND email <> 'a\\b'"
        end
      RUBY
      index = parse(content)[:tables]['users'][:indexes].first
      expect(index[:where]).to eq("email\tIS NOT NULL AND email <> 'a\\b'")
    end

    it 'does not read option text inside a quoted where predicate' do
      content = <<~'RUBY'
        create_table "users", force: :cascade do |t|
          t.string "note"
          t.index ["note"], name: "index_users_on_note", where: "note = 'unique: true, name: \"x\"'"
        end
      RUBY
      index = parse(content)[:tables]['users'][:indexes].first
      expect(index).to include(name: 'index_users_on_note', unique: false, where: %q(note = 'unique: true, name: "x"'))
    end

    it 'does not treat t.index lines as columns' do
      columns = parse(content)[:tables]['users'][:columns]
      expect(columns.pluck(:name)).to eq(%w[account_id email created_at])
    end

    it 'leaves other tables without indexes' do
      expect(parse(content)[:tables]['posts'][:indexes]).to eq([])
    end

    it 'ignores t.index lines of an excluded table' do
      config.excluded_tables << 'users'
      expect(parse(content)[:tables].keys).to eq(['posts'])
    end
  end

  # ---------------------------------------------------------------------------
  # Internal table filtering
  # ---------------------------------------------------------------------------
  describe 'internal table filtering' do
    let(:content) do
      <<~RUBY
        ActiveRecord::Schema[7.2].define(version: 2024_01_01_000000) do
          create_table "ar_internal_metadata", force: :cascade do |t|
            t.string "key"
          end
          create_table "schema_migrations", force: :cascade do |t|
            t.string "version"
          end
          create_table "users", force: :cascade do |t|
            t.string "email"
          end
        end
      RUBY
    end

    it 'excludes ar_internal_metadata' do
      expect(parse(content)[:tables]).not_to have_key('ar_internal_metadata')
    end

    it 'excludes schema_migrations' do
      expect(parse(content)[:tables]).not_to have_key('schema_migrations')
    end

    it 'keeps application tables' do
      expect(parse(content)[:tables]).to have_key('users')
    end
  end

  # ---------------------------------------------------------------------------
  # Config-driven exclusions
  # ---------------------------------------------------------------------------
  describe 'config-driven exclusions' do
    let(:content) do
      <<~RUBY
        ActiveRecord::Schema[7.2].define(version: 2024_01_01_000000) do
          create_table "users", force: :cascade do |t|
            t.string "email"
          end
          create_table "posts", force: :cascade do |t|
            t.string "title"
          end
          create_table "audit_logs", force: :cascade do |t|
            t.string "action"
          end
        end
      RUBY
    end

    after { config.excluded_tables.clear }

    it 'excludes a table listed in config.excluded_tables' do
      config.excluded_tables << 'users'
      expect(parse(content)[:tables]).not_to have_key('users')
    end

    it 'keeps tables not in the exclusion list' do
      config.excluded_tables << 'users'
      expect(parse(content)[:tables]).to have_key('posts')
    end

    it 'supports glob patterns in excluded_tables' do
      config.excluded_tables << 'audit_*'
      expect(parse(content)[:tables]).not_to have_key('audit_logs')
    end
  end
end
