# Tasks: Web Crawling System

**Input**: Design documents from `/specs/005-darkk-must-support/`
**Prerequisites**: plan.md (✓), research.md (✓), data-model.md (✓), contracts/ (✓)

## Execution Flow (main)
```
1. Load plan.md from feature directory
   → ✓ Found: Ruby 3.2+ with existing darkk gems, single project structure
2. Load optional design documents:
   → data-model.md: Entities CrawlSession, CrawlTarget, LinkRelationship
   → contracts/: CLI and library contracts found
   → research.md: Technical decisions resolved
3. Generate tasks by category:
   → Setup: database migrations, library structure
   → Tests: contract tests, integration tests (TDD enforced)
   → Core: models, crawler components, CLI
   → Integration: existing darkk components
   → Polish: unit tests, documentation
4. Apply task rules:
   → Different files = marked [P] for parallel
   → Same file = sequential (no [P])
   → Tests before implementation (NON-NEGOTIABLE)
5. Number tasks sequentially (T001, T002...)
6. Generated dependency graph with TDD enforcement
7. Created parallel execution examples
8. Validate task completeness: ✓ All contracts, entities, scenarios covered
```

## Format: `[ID] [P?] Description`
- **[P]**: Can run in parallel (different files, no dependencies)
- Exact file paths included in task descriptions

## Path Conventions
Using single project structure (`lib/`, `spec/`) per existing darkk architecture

## Phase 3.1: Database Setup
- [ ] T001 Create database migration 004_create_crawl_sessions.rb with CrawlSession table schema
- [ ] T002 Create database migration 005_create_crawl_targets.rb with CrawlTarget table schema
- [ ] T003 Create database migration 006_enhance_content_relationships.rb adding crawl fields to existing table
- [ ] T004 Run database migrations and verify schema changes

## Phase 3.2: Tests First (TDD) ⚠️ MUST COMPLETE BEFORE 3.3
**CRITICAL: These tests MUST be written and MUST FAIL before ANY implementation**

### Contract Tests
- [ ] T005 [P] Contract test for darkk crawl CLI command in spec/contract/cli/crawl_command_spec.rb
- [ ] T006 [P] Contract test for Darkk::Crawler.crawl method in spec/contract/crawler/crawl_method_spec.rb
- [ ] T007 [P] Contract test for Darkk::Crawler.resume_session method in spec/contract/crawler/session_management_spec.rb
- [ ] T008 [P] Contract test for crawler progress callbacks in spec/contract/crawler/callback_interface_spec.rb

### Integration Tests
- [ ] T009 [P] Integration test single URL crawl scenario in spec/integration/crawling/single_url_crawl_spec.rb
- [ ] T010 [P] Integration test multi-URL crawl with limits in spec/integration/crawling/multi_url_crawl_spec.rb
- [ ] T011 [P] Integration test concurrent crawling in spec/integration/crawling/concurrent_crawl_spec.rb
- [ ] T012 [P] Integration test session management (start/stop/resume) in spec/integration/crawling/session_management_spec.rb
- [ ] T013 [P] Integration test link extraction and filtering in spec/integration/crawling/link_extraction_spec.rb
- [ ] T014 [P] Integration test crawl limits enforcement in spec/integration/crawling/limits_enforcement_spec.rb
- [ ] T015 [P] Integration test content storage integration in spec/integration/crawling/content_storage_spec.rb

## Phase 3.3: Core Implementation (ONLY after tests are failing)

### Data Models
- [ ] T016 [P] CrawlSession model in lib/darkk/models/crawl_session.rb with validations and state transitions
- [ ] T017 [P] CrawlTarget model in lib/darkk/models/crawl_target.rb with status management and relationships
- [ ] T018 Enhance existing ContentRelationship model with crawl-specific fields in lib/darkk/models/content_relationship.rb

### Core Crawler Components
- [ ] T019 [P] Darkk::Crawler main interface in lib/darkk/crawler.rb with public API methods
- [ ] T020 [P] Crawler::Session class in lib/darkk/crawler/session.rb for session lifecycle management
- [ ] T021 [P] Crawler::Worker class in lib/darkk/crawler/worker.rb for URL processing threads
- [ ] T022 [P] Crawler::Queue class in lib/darkk/crawler/queue.rb for thread-safe URL queue management
- [ ] T023 [P] Crawler::LinkExtractor class in lib/darkk/crawler/link_extractor.rb for HTML link discovery
- [ ] T024 [P] Crawler::ConfigurationValidator class in lib/darkk/crawler/configuration_validator.rb

### CLI Implementation
- [ ] T025 Add crawl command to CLI in lib/darkk/cli.rb integrating with argument parsing
- [ ] T026 Implement crawl command options parsing and validation in lib/darkk/cli/crawl_command.rb
- [ ] T027 Add progress display and output formatting for crawl command
- [ ] T028 Implement session management CLI subcommands (list, resume, stop)

## Phase 3.4: Integration
- [ ] T029 Integrate crawler with existing TorClient for HTTP requests
- [ ] T030 Integrate crawler with existing ContentStorage for automatic content saving
- [ ] T031 Add crawler progress logging using existing Darkk::Logger
- [ ] T032 Update existing database connection to support new crawler tables

## Phase 3.5: Polish

### Unit Tests
- [ ] T033 [P] Unit tests for CrawlSession model validations in spec/unit/models/crawl_session_spec.rb
- [ ] T034 [P] Unit tests for CrawlTarget model state transitions in spec/unit/models/crawl_target_spec.rb
- [ ] T035 [P] Unit tests for LinkExtractor filtering logic in spec/unit/crawler/link_extractor_spec.rb
- [ ] T036 [P] Unit tests for ConfigurationValidator in spec/unit/crawler/configuration_validator_spec.rb
- [ ] T037 [P] Unit tests for Queue thread safety in spec/unit/crawler/queue_spec.rb

### Performance & Documentation
- [ ] T038 Performance test crawling 1000+ URLs within time limits in spec/performance/large_crawl_performance_spec.rb
- [ ] T039 [P] Update CLAUDE.md with crawler functionality and commands
- [ ] T040 [P] Add crawler examples to demo.rb
- [ ] T041 Remove code duplication and refactor common patterns
- [ ] T042 Run quickstart.md scenarios as manual verification

## Dependencies
- Database setup (T001-T004) before all other tasks
- Tests (T005-T015) before implementation (T016-T032)
- Models (T016-T018) before core components (T019-T024)
- Core components before CLI (T025-T028)
- Core implementation before integration (T029-T032)
- Everything before polish (T033-T042)

## Parallel Execution Examples

### Launch Database Setup
```bash
# Sequential database tasks
Task: "Create crawl_sessions migration"
Task: "Create crawl_targets migration"
Task: "Enhance content_relationships migration"
Task: "Run migrations"
```

### Launch Contract Tests (Phase 3.2)
```bash
# All contract tests can run in parallel
Task: "Contract test darkk crawl CLI command in spec/contract/cli/crawl_command_spec.rb"
Task: "Contract test Darkk::Crawler.crawl in spec/contract/crawler/crawl_method_spec.rb"
Task: "Contract test session management in spec/contract/crawler/session_management_spec.rb"
Task: "Contract test callback interface in spec/contract/crawler/callback_interface_spec.rb"
```

### Launch Integration Tests (Phase 3.2 continued)
```bash
# All integration tests can run in parallel
Task: "Integration test single URL crawl in spec/integration/crawling/single_url_crawl_spec.rb"
Task: "Integration test multi-URL crawl in spec/integration/crawling/multi_url_crawl_spec.rb"
Task: "Integration test concurrent crawling in spec/integration/crawling/concurrent_crawl_spec.rb"
Task: "Integration test session management in spec/integration/crawling/session_management_spec.rb"
Task: "Integration test link extraction in spec/integration/crawling/link_extraction_spec.rb"
Task: "Integration test limits enforcement in spec/integration/crawling/limits_enforcement_spec.rb"
Task: "Integration test content storage in spec/integration/crawling/content_storage_spec.rb"
```

### Launch Model Creation (Phase 3.3)
```bash
# Model files are independent
Task: "CrawlSession model in lib/darkk/models/crawl_session.rb"
Task: "CrawlTarget model in lib/darkk/models/crawl_target.rb"
```

### Launch Core Components (Phase 3.3 continued)
```bash
# Core crawler components are independent
Task: "Darkk::Crawler interface in lib/darkk/crawler.rb"
Task: "Crawler::Session in lib/darkk/crawler/session.rb"
Task: "Crawler::Worker in lib/darkk/crawler/worker.rb"
Task: "Crawler::Queue in lib/darkk/crawler/queue.rb"
Task: "Crawler::LinkExtractor in lib/darkk/crawler/link_extractor.rb"
Task: "Crawler::ConfigurationValidator in lib/darkk/crawler/configuration_validator.rb"
```

### Launch Unit Tests (Phase 3.5)
```bash
# Unit tests are independent
Task: "Unit tests for CrawlSession in spec/unit/models/crawl_session_spec.rb"
Task: "Unit tests for CrawlTarget in spec/unit/models/crawl_target_spec.rb"
Task: "Unit tests for LinkExtractor in spec/unit/crawler/link_extractor_spec.rb"
Task: "Unit tests for ConfigurationValidator in spec/unit/crawler/configuration_validator_spec.rb"
Task: "Unit tests for Queue in spec/unit/crawler/queue_spec.rb"
```

## Notes
- [P] tasks target different files with no dependencies
- All tests MUST fail before implementing corresponding functionality
- Commit after each completed task
- Follow existing darkk code conventions and patterns
- Use existing gems (concurrent-ruby, nokogiri) rather than adding new dependencies

## Task Verification Checklist
- ✓ All contracts from contracts/ have corresponding test tasks
- ✓ All entities from data-model.md have model creation tasks
- ✓ All CLI commands from contracts have implementation tasks
- ✓ All quickstart scenarios have integration test coverage
- ✓ TDD order enforced with tests before implementation
- ✓ Parallel execution maximized for independent tasks
- ✓ Integration with existing darkk components planned