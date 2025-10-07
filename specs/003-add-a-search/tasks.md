# Tasks: Onion URL Search

**Input**: Design documents from `/specs/003-add-a-search/`
**Prerequisites**: plan.md (required), research.md, data-model.md, contracts/, quickstart.md

## Execution Flow (main)
```
1. Load plan.md from feature directory
   → Tech stack: Ruby 3.2+, Net::HTTP, Socksify (existing Tor integration)
   → Structure: Single project (CLI library extension)
2. Load design documents:
   → data-model.md: SearchQuery, SearchResult, SearchResultSet, SearchProvider entities
   → contracts/: CLI interface + Provider interface contracts
   → research.md: Ahmia/DuckDuckGo providers, onion validation, output formats
3. Generate tasks by category:
   → Setup: Library structure, directory creation
   → Tests: contract tests, integration tests (TDD mandatory)
   → Core: data models, search providers, URL validation
   → Integration: CLI command integration
   → Polish: unit tests, error handling, documentation
4. Apply task rules:
   → Different files = mark [P] for parallel
   → Tests before implementation (constitutional requirement)
5. Number tasks T001-T018
6. Dependencies: Setup → Tests → Models → Services → CLI → Polish
7. Parallel execution: [P] tasks can run concurrently
8. Validation: All contracts tested, all entities modeled
```

## Format: `[ID] [P?] Description`
- **[P]**: Can run in parallel (different files, no dependencies)
- Include exact file paths in descriptions

## Path Conventions
Single project structure (from plan.md):
- **Library**: `lib/darkk/search.rb`, `lib/darkk/search/`
- **Models**: `lib/darkk/search/models/`
- **Providers**: `lib/darkk/search/providers/`
- **CLI**: `lib/darkk/cli.rb` (extend existing)
- **Tests**: `spec/contract/search/`, `spec/integration/search/`, `spec/unit/search/`

## Phase 3.1: Setup
- [ ] T001 Create search library directory structure in lib/darkk/search/
- [ ] T002 [P] Create search test directories in spec/contract/search/, spec/integration/search/, spec/unit/search/
- [ ] T003 [P] Create search provider directories in lib/darkk/search/providers/

## Phase 3.2: Tests First (TDD) ⚠️ MUST COMPLETE BEFORE 3.3
**CRITICAL: These tests MUST be written and MUST FAIL before ANY implementation**

### Contract Tests (from contracts/ directory)
- [ ] T004 [P] Contract test search CLI command in spec/contract/search/test_search_cli.rb
- [ ] T005 [P] Contract test Ahmia provider interface in spec/contract/search/test_ahmia_provider.rb
- [ ] T006 [P] Contract test DuckDuckGo provider interface in spec/contract/search/test_duckduckgo_provider.rb

### Integration Tests (from quickstart scenarios)
- [ ] T007 [P] Integration test basic search functionality in spec/integration/search/test_basic_search.rb
- [ ] T008 [P] Integration test provider fallback mechanism in spec/integration/search/test_provider_fallback.rb
- [ ] T009 [P] Integration test onion URL filtering in spec/integration/search/test_onion_filtering.rb
- [ ] T010 [P] Integration test output format options in spec/integration/search/test_output_formats.rb

## Phase 3.3: Core Implementation (ONLY after tests are failing)

### Data Models (from data-model.md entities)
- [ ] T011 [P] Create SearchQuery model in lib/darkk/search/models/search_query.rb
- [ ] T012 [P] Create SearchResult model in lib/darkk/search/models/search_result.rb
- [ ] T013 [P] Create SearchResultSet model in lib/darkk/search/models/search_result_set.rb
- [ ] T014 [P] Create SearchProvider base class in lib/darkk/search/providers/base.rb

### Provider Implementation
- [ ] T015 [P] Implement Ahmia provider in lib/darkk/search/providers/ahmia.rb
- [ ] T016 [P] Implement DuckDuckGo provider in lib/darkk/search/providers/duckduckgo.rb
- [ ] T017 Create main Search service orchestrator in lib/darkk/search.rb

## Phase 3.4: Integration
- [ ] T018 Extend CLI with search command in lib/darkk/cli.rb

## Phase 3.5: Polish
- [ ] T019 [P] Unit tests for URL validation edge cases in spec/unit/search/test_url_validation.rb
- [ ] T020 [P] Unit tests for search query validation in spec/unit/search/test_search_query.rb
- [ ] T021 [P] Error handling and logging throughout search pipeline
- [ ] T022 [P] Performance tests for concurrent search operations in spec/performance/test_search_performance.rb

## Dependencies
```
T001-T003 (Setup) → T004-T010 (Tests) → T011-T017 (Core) → T018 (Integration) → T019-T022 (Polish)

Specific blockers:
- T001 (directory structure) blocks T011-T017 (models and providers)
- T003 (provider directories) blocks T015-T016 (provider implementations)
- T017 (search service) requires T011-T016 (all models and providers)
- T018 (CLI integration) requires T017 (search service)
```

## Parallel Execution Examples

### Phase 3.2: All contract and integration tests in parallel
```bash
# Launch T004-T006 together (different contract files):
Task: "Contract test search CLI command in spec/contract/search/test_search_cli.rb"
Task: "Contract test Ahmia provider interface in spec/contract/search/test_ahmia_provider.rb"
Task: "Contract test DuckDuckGo provider interface in spec/contract/search/test_duckduckgo_provider.rb"

# Launch T007-T010 together (different integration scenarios):
Task: "Integration test basic search functionality in spec/integration/search/test_basic_search.rb"
Task: "Integration test provider fallback mechanism in spec/integration/search/test_provider_fallback.rb"
Task: "Integration test onion URL filtering in spec/integration/search/test_onion_filtering.rb"
Task: "Integration test output format options in spec/integration/search/test_output_formats.rb"
```

### Phase 3.3: Core models and providers in parallel
```bash
# Launch T011-T014 together (different model files):
Task: "Create SearchQuery model in lib/darkk/search/models/search_query.rb"
Task: "Create SearchResult model in lib/darkk/search/models/search_result.rb"
Task: "Create SearchResultSet model in lib/darkk/search/models/search_result_set.rb"
Task: "Create SearchProvider base class in lib/darkk/search/providers/base.rb"

# Launch T015-T016 together (different provider files):
Task: "Implement Ahmia provider in lib/darkk/search/providers/ahmia.rb"
Task: "Implement DuckDuckGo provider in lib/darkk/search/providers/duckduckgo.rb"
```

### Phase 3.5: Polish tasks in parallel
```bash
# Launch T019-T022 together (different test and performance files):
Task: "Unit tests for URL validation edge cases in spec/unit/search/test_url_validation.rb"
Task: "Unit tests for search query validation in spec/unit/search/test_search_query.rb"
Task: "Error handling and logging throughout search pipeline"
Task: "Performance tests for concurrent search operations in spec/performance/test_search_performance.rb"
```

## Task Generation Rules Applied

1. **From Contracts**:
   - search_cli.yaml → T004 (CLI contract test)
   - search_provider_interface.yaml → T005-T006 (provider contract tests)

2. **From Data Model**:
   - SearchQuery entity → T011 (model creation)
   - SearchResult entity → T012 (model creation)
   - SearchResultSet entity → T013 (model creation)
   - SearchProvider entity → T014 (base class creation)

3. **From Research Decisions**:
   - Ahmia.fi primary provider → T015 (Ahmia provider implementation)
   - DuckDuckGo fallback provider → T016 (DuckDuckGo provider implementation)

4. **From Quickstart Scenarios**:
   - Basic search scenario → T007 (integration test)
   - Provider fallback scenario → T008 (integration test)
   - URL filtering scenario → T009 (integration test)
   - Output formats scenario → T010 (integration test)

5. **Ordering**:
   - Setup (T001-T003) before everything
   - Tests (T004-T010) before implementation (constitutional TDD requirement)
   - Models (T011-T014) before providers (T015-T016)
   - Core services (T017) before CLI integration (T018)
   - Implementation before polish (T019-T022)

## Validation Checklist

- [x] All contracts have corresponding tests (T004-T006)
- [x] All entities have model tasks (T011-T014)
- [x] All tests come before implementation (Phase 3.2 before 3.3)
- [x] Parallel tasks truly independent (different files, no shared state)
- [x] Each task specifies exact file path
- [x] No task modifies same file as another [P] task
- [x] Constitutional TDD requirement enforced (tests must fail first)
- [x] Provider abstraction implemented (T014-T016)
- [x] CLI integration preserves existing functionality (T018)

## Notes
- **[P] tasks** = different files, no dependencies, can run concurrently
- **Verify tests fail** before implementing (constitutional requirement)
- **Commit after each task** for proper git history
- **Real Tor connections** in integration tests (constitutional requirement)
- **Constitutional compliance**: TDD mandatory, library-first, CLI interface, Ruby preference
- **Privacy preservation**: No logging of search queries, stateless operation
- **Minimal dependencies**: Uses existing Net::HTTP and Socksify infrastructure