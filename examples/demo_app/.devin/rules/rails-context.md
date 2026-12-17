# DemoApp — Rails 8.1.4.1

## Anti-hallucination rules

- Verify a column, association, route, helper, or gem with the `rails_*` tools before writing code that uses it; names from memory may not exist in this app.
- Mark assumptions with `[ASSUMPTION]` so a reviewer can check them.
- Query conventions and gems before scaffolding; this app may differ from Rails defaults.
- Check the inheritance chain (filters, concerns, STI) before editing a controller or model; inherited behavior is easy to miss.
- Treat empty tool output as a finding (the thing may not exist), not a gap to fill in.
- Re-query after writes; earlier tool output does not reflect your change.

## Stack
- Database: static_parse — 3 tables
- Models: 3
- Routes: 16 total — 2 controller classes (4 names in routing — can exceed class count when routes reference engines or non-file controllers)
- Endpoint focus: posts: 9 routes — `rails_get_routes(controller:"posts", detail:"summary")`; rails/info: 4 routes — `rails_get_routes(controller:"rails/info", detail:"summary")`; comments: 2 routes — `rails_get_routes(controller:"comments", detail:"summary")`
- Migrations: 0 total, 0 pending

database: sqlite3
files: activestorage
testing: minitest
utilities: nokogiri, faraday

## Key Models
- Post [cols: title:string, body:text, published:boolean]
- User [cols: email:string, name:string]
- Comment [cols: body:text, post:references]

## Key Config Files
- `config/database.yml`
- `config/application.rb`
- `Gemfile`

## Key Considerations
- Performance: N+1s, indexes. Use `rails_get_schema`.
- Security: Sanitize input, strong params.
- Data Drift: Use MCP tools for live data.

## Commands
- `bin/dev` — dev server
- Tests: confirm the command via `rails_get_test_info` or the CI config
- `bundle exec rubocop` — linter, if the project uses it
- `rails db:migrate` — migrations

## MCP Tools (detail:"summary"|"standard"|"full")
- rails_get_schema(table:"name"|detail:"sum"|limit:N)
- rails_get_model_details(model:"Name"|detail:"sum")
- rails_get_routes(controller:"name"|detail:"sum"|limit:N)
- rails_get_controllers(controller:"Name"|detail:"sum")
- rails_get_config — cache, session, middleware
- rails_get_test_info — framework, factories, CI
- rails_get_gems — categorized gems
- rails_get_conventions — architecture patterns
- `rails_search_code(pattern:"regex"|file_type:"rb"|max_results:N)`
Start with detail:"summary", then drill into specifics.

## Behavioral Rules
- Adhere to Conventions
- Schema as Source of Truth
- Respect Existing Logic
- Write Tests
- Verify Correctness with tests, and `rubocop` if used