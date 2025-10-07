# Tasks: Darkk - Darkweb Scraper

**Input**: Design documents from `/specs/001-base-system/`
**Prerequisites**: plan.md (Ruby 3.2+, socksify, nokogiri), research.md, data-model.md, quickstart.md

## Execution Flow (main)
```
1. Load plan.md from feature directory
    If not found: ERROR "No implementation plan found"
    Extract: Ruby 3.2+, socksify, nokogiri, concurrent-ruby, SQLite3
2. Load optional design documents:
    data-model.md: Extract entities  ScrapedContent, Session, ScrapeTarget, TorCircuit
    research.md: Extract decisions  Tor SOCKS5, thread pool, WAL mode
3. Generate tasks by category:
    Setup: Ruby gem init, dependencies, RuboCop
    Tests: integration tests for scraping scenarios
    Core: models, Tor client, scraper, parser, storage, CLI
    Integration: database setup, logging, configuration
    Polish: unit tests, performance validation, documentation
4. Apply task rules:
    Different files = mark [P] for parallel
    Same file = sequential (no [P])
    Tests before implementation (TDD)
5. Number tasks sequentially (T001, T002...)
6. Generate dependency graph
7. Create parallel execution examples
8. Return: SUCCESS (tasks ready for execution)
```

## Format: `[ID] [P?] Description`
- **[P]**: Can run in parallel (different files, no dependencies)
- Include exact file paths in descriptions

## Path Conventions
Based on plan.md structure:
```
lib/darkk/          # Library modules
bin/                # CLI executable
spec/contract/      # Contract tests
spec/integration/   # Integration tests  
spec/unit/          # Unit tests
config/             # Configuration files
```

## Phase 3.1: Setup
- [ ] T001 Create Ruby gem project structure with lib/, bin/, spec/ directories
- [ ] T002 Initialize Gemfile with socksify, nokogiri, concurrent-ruby, sqlite3, rspec dependencies  
- [ ] T003 [P] Configure RuboCop linting with .rubocop.yml for Ruby style enforcement
- [ ] T004 [P] Create config/darkk.yml.example with Tor proxy and scraping defaults

## Phase 3.2: Tests First (TDD)  MUST COMPLETE BEFORE 3.3
**CRITICAL: These tests MUST be written and MUST FAIL before ANY implementation**
- [ ] T005 [P] Integration test single URL scraping in spec/integration/single_url_scraping_spec.rb
- [ ] T006 [P] Integration test batch scraping from file in spec/integration/batch_scraping_spec.rb  
- [ ] T007 [P] Integration test error handling for invalid URLs in spec/integration/error_handling_spec.rb
- [ ] T008 [P] Integration test concurrent scraping with thread pool in spec/integration/concurrent_scraping_spec.rb
- [ ] T009 [P] Integration test Tor circuit rotation in spec/integration/tor_circuit_spec.rb
- [ ] T010 [P] Integration test content deduplication via SHA256 in spec/integration/deduplication_spec.rb
- [ ] T011 [P] Contract test CLI argument parsing in spec/contract/cli_interface_spec.rb
- [ ] T012 [P] Contract test configuration file loading in spec/contract/configuration_spec.rb

## Phase 3.3: Core Implementation (ONLY after tests are failing)
- [ ] T013 [P] ScrapedContent model in lib/darkk/models/scraped_content.rb with validations
- [ ] T014 [P] Session model in lib/darkk/models/session.rb with UUID generation
- [ ] T015 [P] ScrapeTarget model in lib/darkk/models/scrape_target.rb with state transitions
- [ ] T016 [P] TorCircuit model in lib/darkk/models/tor_circuit.rb for circuit tracking
- [ ] T017 [P] Storage class in lib/darkk/storage.rb for SQLite3 database operations with WAL mode
- [ ] T018 [P] TorClient class in lib/darkk/tor_client.rb for SOCKS5 proxy connection via socksify
- [ ] T019 [P] Parser class in lib/darkk/parser.rb for HTML extraction using Nokogiri
- [ ] T020 Scraper class in lib/darkk/scraper.rb orchestrating Tor, parsing, and storage
- [ ] T021 Version module in lib/darkk/version.rb defining 0.1.0
- [ ] T022 Main library file lib/darkk.rb requiring all components
- [ ] T023 CLI executable in bin/darkk with argument parsing and command dispatch

## Phase 3.4: Integration
- [ ] T024 Database initialization with SQLite schema from data-model.md in lib/darkk/storage.rb
- [ ] T025 Configuration loading YAML with defaults in lib/darkk/configuration.rb
- [ ] T026 Structured JSON logging with error context in lib/darkk/logger.rb  
- [ ] T027 Thread pool management for concurrent scraping in lib/darkk/scraper.rb
- [ ] T028 Content filesystem storage with gzip compression in lib/darkk/storage.rb
- [ ] T029 Tor circuit rotation via NEWNYM signal in lib/darkk/tor_client.rb
- [ ] T030 Rate limiting and polite delays between requests in lib/darkk/scraper.rb

## Phase 3.5: Polish
- [ ] T031 [P] Unit tests for URL validation in spec/unit/scraped_content_spec.rb
- [ ] T032 [P] Unit tests for HTML parsing edge cases in spec/unit/parser_spec.rb  
- [ ] T033 [P] Unit tests for configuration validation in spec/unit/configuration_spec.rb
- [ ] T034 [P] Performance test handling 100 URLs under memory constraints in spec/performance/memory_usage_spec.rb
- [ ] T035 [P] Performance test 10+ concurrent connections in spec/performance/concurrency_spec.rb
- [ ] T036 [P] Create quickstart validation script based on quickstart.md scenarios
- [ ] T037 [P] Generate rdoc documentation for library API
- [ ] T038 Remove code duplication and refactor based on RuboCop analysis

## Dependencies
- Setup (T001-T004) before everything
- Tests (T005-T012) before implementation (T013-T023)
- Models (T013-T016) before services (T017-T019)  
- Services before scraper orchestration (T020)
- Core library (T022) before CLI (T023)
- Integration (T024-T030) after core implementation
- Polish (T031-T038) after integration complete

## Parallel Example
```bash
# Launch model creation tasks together:
Task: "ScrapedContent model in lib/darkk/models/scraped_content.rb with validations"
Task: "Session model in lib/darkk/models/session.rb with UUID generation"  
Task: "ScrapeTarget model in lib/darkk/models/scrape_target.rb with state transitions"
Task: "TorCircuit model in lib/darkk/models/tor_circuit.rb for circuit tracking"

# Launch integration tests together:
Task: "Integration test single URL scraping in spec/integration/single_url_scraping_spec.rb"
Task: "Integration test batch scraping from file in spec/integration/batch_scraping_spec.rb"
Task: "Integration test error handling for invalid URLs in spec/integration/error_handling_spec.rb"
```

## Notes
- [P] tasks = different files, no dependencies
- All integration tests must use real Tor connection (per constitution)
- Tests must fail initially (RED-GREEN-Refactor enforced)
- Commit after each task completion
- Use VCR for recording Tor HTTP interactions in tests
- SQLite WAL mode enables concurrent read access

## Task Generation Rules
*Applied during main() execution*

1. **From Data Model**:
   - ScrapedContent, Session, ScrapeTarget, TorCircuit  model tasks [P]
   - Relationships  service layer tasks (Storage, TorClient, Parser)
   
2. **From Research Decisions**:
   - socksify gem  TorClient implementation
   - concurrent-ruby  thread pool in Scraper
   - Nokogiri  Parser implementation
   - SQLite3 WAL mode  Storage implementation
   
3. **From Quickstart Scenarios**:
   - Single URL scraping  integration test [P]
   - Batch file scraping  integration test [P] 
   - Error handling  integration test [P]
   - Concurrent usage  integration test [P]

4. **Ordering**:
   - Setup  Tests  Models  Services  Scraper  CLI  Integration  Polish
   - Models can be parallel, services depend on models
   - Integration depends on core implementation

## Validation Checklist  
*GATE: Checked by main() before returning*

- [x] All entities have model tasks (ScrapedContent, Session, ScrapeTarget, TorCircuit)
- [x] All quickstart scenarios have integration tests  
- [x] All tests come before implementation (T005-T012 before T013-T023)
- [x] Parallel tasks truly independent (different files)
- [x] Each task specifies exact file path
- [x] No task modifies same file as another [P] task
- [x] TDD order enforced: ContractIntegrationImplementationUnit
- [x] Constitutional requirements met: real dependencies, no mocks for integration