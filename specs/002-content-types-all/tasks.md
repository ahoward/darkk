# Tasks: Multi-Format Content Storage and Preservation

**Input**: Design documents from `/specs/002-content-types-all/`
**Prerequisites**: plan.md (required), research.md, data-model.md, contracts/

## Execution Flow (main)
```
1. Load plan.md from feature directory
   → Tech stack: Ruby 3.2+, aws-sdk-s3, parallel, mini_mime
   → Structure: Single project (CLI library)
2. Load design documents:
   → data-model.md: ScrapedContent, ContentRelationship, StorageBackend entities
   → contracts/: CLI + Storage backend interface contracts
   → research.md: Content type detection, streaming, S3 abstraction
3. Generate tasks by category:
   → Setup: dependencies, migrations, structure
   → Tests: contract tests, integration tests (TDD mandatory)
   → Core: models, storage backends, content detection
   → Integration: CLI commands, storage abstraction
   → Polish: unit tests, verification, documentation
4. Apply task rules:
   → Different files = mark [P] for parallel
   → Tests before implementation (constitutional requirement)
5. Number tasks T001-T032
6. Dependencies: Setup → Tests → Models → Services → CLI → Polish
7. Parallel execution: [P] tasks can run concurrently
8. Validation: All contracts tested, all entities modeled
```

## Format: `[ID] [P?] Description`
- **[P]**: Can run in parallel (different files, no dependencies)
- Include exact file paths in descriptions

## Path Conventions
Single project structure (from plan.md):
- **Models**: `lib/darkk/models/`
- **Services**: `lib/darkk/`
- **Storage**: `lib/darkk/storage/`
- **CLI**: `bin/darkk` (extend existing)
- **Tests**: `spec/contract/`, `spec/integration/`, `spec/unit/`

## Phase 3.1: Setup
- [ ] T001 Add new gem dependencies to Gemfile: aws-sdk-s3, parallel, mini_mime
- [ ] T002 Create database migrations for content storage extensions in db/migrate/
- [ ] T003 [P] Create lib/darkk/storage/ directory structure for storage backends
- [ ] T004 [P] Create spec/contract/content_storage/ directory for contract tests

## Phase 3.2: Tests First (TDD) ⚠️ MUST COMPLETE BEFORE 3.3
**CRITICAL: These tests MUST be written and MUST FAIL before ANY implementation**

### Contract Tests (from contracts/ directory)
- [ ] T005 [P] Contract test CLI store command in spec/contract/content_storage/test_cli_store.rb
- [ ] T006 [P] Contract test CLI retrieve command in spec/contract/content_storage/test_cli_retrieve.rb
- [ ] T007 [P] Contract test CLI list command in spec/contract/content_storage/test_cli_list.rb
- [ ] T008 [P] Contract test CLI verify command in spec/contract/content_storage/test_cli_verify.rb
- [ ] T009 [P] Contract test S3 storage backend in spec/contract/storage/test_s3_backend.rb
- [ ] T010 [P] Contract test filesystem storage backend in spec/contract/storage/test_filesystem_backend.rb

### Integration Tests (from quickstart scenarios)
- [ ] T011 [P] Integration test store HTML with embedded resources in spec/integration/test_html_storage.rb
- [ ] T012 [P] Integration test store binary content (PDF/image/video) in spec/integration/test_binary_storage.rb
- [ ] T013 [P] Integration test content type detection and fallback in spec/integration/test_content_detection.rb
- [ ] T014 [P] Integration test integrity verification with checksums in spec/integration/test_integrity_verification.rb
- [ ] T015 [P] Integration test storage backend switching in spec/integration/test_storage_backends.rb

## Phase 3.3: Core Implementation (ONLY after tests are failing)

### Database Models (from data-model.md entities)
- [ ] T016 [P] Extend ScrapedContent model with new fields in lib/darkk/models/scraped_content.rb
- [ ] T017 [P] Create ContentRelationship model in lib/darkk/models/content_relationship.rb
- [ ] T018 [P] Create StorageBackend model in lib/darkk/models/storage_backend.rb

### Storage Backend Abstraction
- [ ] T019 [P] Create storage interface module in lib/darkk/storage/base.rb
- [ ] T020 [P] Implement S3 storage backend in lib/darkk/storage/s3_backend.rb
- [ ] T021 [P] Implement filesystem storage backend in lib/darkk/storage/filesystem_backend.rb
- [ ] T022 Storage backend factory and configuration in lib/darkk/storage/factory.rb

### Content Processing Core
- [ ] T023 [P] Content type detection service in lib/darkk/content_type_detector.rb
- [ ] T024 [P] Streaming content processor in lib/darkk/content_processor.rb
- [ ] T025 [P] Checksum and integrity validation in lib/darkk/integrity_validator.rb
- [ ] T026 Content storage orchestration service in lib/darkk/content_storage.rb

## Phase 3.4: Integration

### CLI Commands Integration
- [ ] T027 Extend bin/darkk with content-storage subcommand and option parsing
- [ ] T028 Implement store command with URL processing and storage routing
- [ ] T029 Implement retrieve command with ID/URL lookup and content delivery
- [ ] T030 Implement list command with filtering and format options
- [ ] T031 Implement verify command with integrity checking and reporting

## Phase 3.5: Polish
- [ ] T032 [P] Unit tests for content type detection edge cases in spec/unit/test_content_type_detector.rb
- [ ] T033 [P] Performance tests for large file streaming in spec/performance/test_streaming.rb
- [ ] T034 [P] Error handling and logging throughout content storage pipeline
- [ ] T035 [P] Update CLAUDE.md with final implementation details
- [ ] T036 Run quickstart.md scenarios for end-to-end validation

## Dependencies
```
T001-T004 (Setup) → T005-T015 (Tests) → T016-T026 (Core) → T027-T031 (Integration) → T032-T036 (Polish)

Specific blockers:
- T002 (migrations) blocks T016-T018 (models)
- T019 (interface) blocks T020-T021 (backends)
- T022 (factory) requires T020-T021 (backend implementations)
- T026 (orchestration) requires T023-T025 (core services)
- T027-T031 (CLI) require T026 (orchestration service)
```

## Parallel Execution Examples

### Phase 3.2: All contract tests in parallel
```bash
# Launch T005-T010 together (different contract files):
Task: "Contract test CLI store command in spec/contract/content_storage/test_cli_store.rb"
Task: "Contract test CLI retrieve command in spec/contract/content_storage/test_cli_retrieve.rb"
Task: "Contract test CLI list command in spec/contract/content_storage/test_cli_list.rb"
Task: "Contract test CLI verify command in spec/contract/content_storage/test_cli_verify.rb"
Task: "Contract test S3 storage backend in spec/contract/storage/test_s3_backend.rb"
Task: "Contract test filesystem storage backend in spec/contract/storage/test_filesystem_backend.rb"

# Launch T011-T015 together (different integration scenarios):
Task: "Integration test store HTML with embedded resources in spec/integration/test_html_storage.rb"
Task: "Integration test store binary content in spec/integration/test_binary_storage.rb"
Task: "Integration test content type detection in spec/integration/test_content_detection.rb"
Task: "Integration test integrity verification in spec/integration/test_integrity_verification.rb"
Task: "Integration test storage backend switching in spec/integration/test_storage_backends.rb"
```

### Phase 3.3: Core models and services in parallel
```bash
# Launch T016-T018 together (different model files):
Task: "Extend ScrapedContent model with new fields in lib/darkk/models/scraped_content.rb"
Task: "Create ContentRelationship model in lib/darkk/models/content_relationship.rb"
Task: "Create StorageBackend model in lib/darkk/models/storage_backend.rb"

# Launch T019-T021 together (different backend files):
Task: "Create storage interface module in lib/darkk/storage/base.rb"
Task: "Implement S3 storage backend in lib/darkk/storage/s3_backend.rb"
Task: "Implement filesystem storage backend in lib/darkk/storage/filesystem_backend.rb"

# Launch T023-T025 together (different service files):
Task: "Content type detection service in lib/darkk/content_type_detector.rb"
Task: "Streaming content processor in lib/darkk/content_processor.rb"
Task: "Checksum and integrity validation in lib/darkk/integrity_validator.rb"
```

## Task Generation Rules Applied

1. **From Contracts**:
   - content_storage_cli.yaml → T005-T008 (CLI contract tests)
   - storage_backend_interface.yaml → T009-T010 (backend contract tests)

2. **From Data Model**:
   - ScrapedContent entity → T016 (model extension)
   - ContentRelationship entity → T017 (new model)
   - StorageBackend entity → T018 (new model)

3. **From Quickstart Scenarios**:
   - HTML storage scenario → T011 (integration test)
   - Binary content scenario → T012 (integration test)
   - Content detection scenario → T013 (integration test)
   - Verification scenario → T014 (integration test)
   - Backend switching scenario → T015 (integration test)

4. **Ordering**:
   - Setup (T001-T004) before everything
   - Tests (T005-T015) before implementation (constitutional TDD requirement)
   - Models (T016-T018) before services (T023-T026)
   - Core services (T019-T026) before CLI integration (T027-T031)
   - Implementation before polish (T032-T036)

## Validation Checklist

- [x] All contracts have corresponding tests (T005-T010)
- [x] All entities have model tasks (T016-T018)
- [x] All tests come before implementation (Phase 3.2 before 3.3)
- [x] Parallel tasks truly independent (different files, no shared state)
- [x] Each task specifies exact file path
- [x] No task modifies same file as another [P] task
- [x] Constitutional TDD requirement enforced (tests must fail first)
- [x] Storage backend abstraction implemented (T019-T022)
- [x] Content processing pipeline complete (T023-T026)
- [x] CLI integration preserves existing functionality (T027-T031)

## Notes
- **[P] tasks** = different files, no dependencies, can run concurrently
- **Verify tests fail** before implementing (constitutional requirement)
- **Commit after each task** for proper git history
- **Real Tor/S3 connections** in integration tests (constitutional requirement)
- **Constitutional compliance**: TDD mandatory, library-first, CLI interface, Ruby preference