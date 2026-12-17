# Shop — Rails 8.0.0

## Anti-hallucination rules

- Verify a column, association, route, helper, or gem with the `rails_*` tools before writing code that uses it; names from memory may not exist in this app.
- Mark assumptions with `[ASSUMPTION]` so a reviewer can check them.
- Query conventions and gems before scaffolding; this app may differ from Rails defaults.
- Check the inheritance chain (filters, concerns, STI) before editing a controller or model; inherited behavior is easy to miss.
- Treat empty tool output as a finding (the thing may not exist), not a gap to fill in.
- Re-query after writes; earlier tool output does not reflect your change.

## Stack
- Database: postgresql — 2 tables
- Models: 2
- Routes: 3 total — 1 controller classes (2 names in routing — can exceed class count when routes reference engines or non-file controllers)
- Endpoint focus: orders: 2 routes — `rails_get_routes(controller:"orders", detail:"summary")`; users: 1 routes — `rails_get_routes(controller:"users", detail:"summary")`

auth: devise
jobs: sidekiq

## Key Models
- User [cols: email:string]
- Order [cols: total_cents:integer]

## Architecture
Detected architectural styles and common patterns:
- hotwire
- service_objects
- sti

## Key Config Files
- `config/database.yml`

## Key Considerations
- Performance: N+1s, indexes. Use `rails_get_schema`.
- Security: Sanitize input, strong params.
- Data Drift: Use MCP tools for live data.

## Commands
- `bin/dev` — dev server
- `bundle exec rspec` — run tests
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