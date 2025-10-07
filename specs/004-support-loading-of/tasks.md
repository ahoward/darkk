# Tasks: Encrypted Environment Variable Support

**Input**: Design documents from `/home/drawohara/gh/ahoward/darkk/specs/004-support-loading-of/`
**Prerequisites**: plan.md (required), research.md, data-model.md, contracts/

## Execution Flow (main)
```
1. Load plan.md from feature directory
   → Ruby 3.2+, dotenv gem, OpenSSL, single library extension
2. Load design documents:
   → data-model.md: 3 entities (EncryptionKey, EncryptedValue, DotenvFile)
   → contracts/: API (6 methods) + CLI (4 subcommands)
   → quickstart.md: 5 integration test scenarios
3. Generate tasks by category:
   → Setup: gem dependencies, project structure
   → Tests: contract tests (10), integration tests (5)
   → Core: data models (3), library methods (6), CLI commands (4)
   → Integration: dotenv loading, key discovery, error handling
   → Polish: unit tests, documentation, quickstart validation
4. Apply task rules: Different files = [P], TDD ordering enforced
5. Number tasks sequentially (T001-T035)
6. SUCCESS: 35 tasks ready for execution
```

## Format: `[ID] [P?] Description`
- **[P]**: Can run in parallel (different files, no dependencies)
- File paths relative to repository root `/home/drawohara/gh/ahoward/darkk/`

## Phase 3.1: Setup
- [ ] T001 Add dotenv gem dependency to Gemfile and run bundle install
- [ ] T002 Create lib/darkk/env_encryption.rb file structure with module skeleton
- [ ] T003 [P] Configure RSpec for new env encryption test files

## Phase 3.2: Tests First (TDD) ⚠️ MUST COMPLETE BEFORE 3.3
**CRITICAL: These tests MUST be written and MUST FAIL before ANY implementation**

### Contract Tests (API)
- [ ] T004 [P] Contract test for load_encrypted_dotenv method in spec/contract/env_encryption/load_encrypted_dotenv_spec.rb
- [ ] T005 [P] Contract test for find_encryption_key method in spec/contract/env_encryption/find_encryption_key_spec.rb
- [ ] T006 [P] Contract test for encrypt_value method in spec/contract/env_encryption/encrypt_value_spec.rb
- [ ] T007 [P] Contract test for decrypt_value method in spec/contract/env_encryption/decrypt_value_spec.rb
- [ ] T008 [P] Contract test for generate_key method in spec/contract/env_encryption/generate_key_spec.rb
- [ ] T009 [P] Contract test for save_key_to_file method in spec/contract/env_encryption/save_key_to_file_spec.rb

### Contract Tests (CLI)
- [ ] T010 [P] Contract test for 'darkk env init' command in spec/contract/cli/env_init_spec.rb
- [ ] T011 [P] Contract test for 'darkk env encrypt' command in spec/contract/cli/env_encrypt_spec.rb
- [ ] T012 [P] Contract test for 'darkk env decrypt' command in spec/contract/cli/env_decrypt_spec.rb
- [ ] T013 [P] Contract test for 'darkk env show' command in spec/contract/cli/env_show_spec.rb

### Integration Tests
- [ ] T014 [P] Integration test for key discovery hierarchy in spec/integration/key_discovery_spec.rb
- [ ] T015 [P] Integration test for dotenv loading with encryption in spec/integration/dotenv_loading_spec.rb
- [ ] T016 [P] Integration test for round-trip encrypt/decrypt workflow in spec/integration/encrypt_decrypt_spec.rb
- [ ] T017 [P] Integration test for CLI workflow (init→encrypt→use) in spec/integration/cli_workflow_spec.rb
- [ ] T018 [P] Integration test for error handling scenarios in spec/integration/error_handling_spec.rb

## Phase 3.3: Core Implementation (ONLY after tests are failing)

### Data Models
- [ ] T019 [P] EncryptionKey class in lib/darkk/env_encryption/encryption_key.rb
- [ ] T020 [P] EncryptedValue class in lib/darkk/env_encryption/encrypted_value.rb
- [ ] T021 [P] DotenvFile class in lib/darkk/env_encryption/dotenv_file.rb

### Library Methods
- [ ] T022 Implement find_encryption_key method in lib/darkk/env_encryption.rb
- [ ] T023 Implement generate_key method in lib/darkk/env_encryption.rb
- [ ] T024 Implement save_key_to_file method in lib/darkk/env_encryption.rb
- [ ] T025 Implement encrypt_value method in lib/darkk/env_encryption.rb
- [ ] T026 Implement decrypt_value method in lib/darkk/env_encryption.rb
- [ ] T027 Implement load_encrypted_dotenv method in lib/darkk/env_encryption.rb

### CLI Integration
- [ ] T028 Add env subcommand parser to lib/darkk/cli.rb
- [ ] T029 Implement 'darkk env init' command handler in lib/darkk/cli.rb
- [ ] T030 Implement 'darkk env encrypt' command handler in lib/darkk/cli.rb
- [ ] T031 Implement 'darkk env decrypt' command handler in lib/darkk/cli.rb
- [ ] T032 Implement 'darkk env show' command handler in lib/darkk/cli.rb

## Phase 3.4: Integration
- [ ] T033 Add error handling and structured logging throughout env_encryption.rb
- [ ] T034 Integrate env_encryption into main darkk configuration loading

## Phase 3.5: Polish
- [ ] T035 [P] Validate quickstart guide scenarios and update if needed

## Dependencies

### Sequential Dependencies
- T001 (dependencies) → T002 (file structure) → T003 (test setup)
- T004-T018 (all tests) → T019-T034 (all implementation)
- T019-T021 (models) → T022-T027 (library methods)
- T022 (key discovery) → T025-T026 (encrypt/decrypt need key discovery)
- T025-T026 (encrypt/decrypt) → T027 (dotenv loading uses decrypt)
- T028 (CLI parser) → T029-T032 (CLI handlers)
- T022-T027 (library methods) → T029-T032 (CLI uses library methods)

### Parallel Groups
**Group A (Contract Tests - API)**: T004, T005, T006, T007, T008, T009
**Group B (Contract Tests - CLI)**: T010, T011, T012, T013
**Group C (Integration Tests)**: T014, T015, T016, T017, T018
**Group D (Data Models)**: T019, T020, T021

## Parallel Example
```bash
# Launch Group A (API Contract Tests) together:
Task: "Contract test for load_encrypted_dotenv method in spec/contract/env_encryption/load_encrypted_dotenv_spec.rb"
Task: "Contract test for find_encryption_key method in spec/contract/env_encryption/find_encryption_key_spec.rb"
Task: "Contract test for encrypt_value method in spec/contract/env_encryption/encrypt_value_spec.rb"
Task: "Contract test for decrypt_value method in spec/contract/env_encryption/decrypt_value_spec.rb"
Task: "Contract test for generate_key method in spec/contract/env_encryption/generate_key_spec.rb"
Task: "Contract test for save_key_to_file method in spec/contract/env_encryption/save_key_to_file_spec.rb"
```

## Detailed Task Specifications

### T004: Contract test for load_encrypted_dotenv method
**File**: `spec/contract/env_encryption/load_encrypted_dotenv_spec.rb`
**Requirements**:
- Test method signature: `load_encrypted_dotenv(file_paths: [])`
- Test return format: `{status:, data:, errors:}` hash structure
- Test with valid file paths, invalid paths, missing encryption key
- Test hierarchical file discovery behavior
- Verify data contains: loaded_files, variables_loaded, encrypted_count, decrypted_count
- Tests must FAIL (no implementation exists yet)

### T010: Contract test for 'darkk env init' command
**File**: `spec/contract/cli/env_init_spec.rb`
**Requirements**:
- Test command: `bundle exec bin/darkk env init`
- Test options: --key-file, --force, --format
- Test JSON and text output formats
- Test success and error scenarios (existing key file without --force)
- Test exit codes: 0 (success), 1 (file exists), 2 (filesystem error)
- Tests must FAIL (CLI not implemented yet)

### T019: EncryptionKey class
**File**: `lib/darkk/env_encryption/encryption_key.rb`
**Requirements**:
- Attributes: value, file_path, source
- Validation: 64-character hex value, valid source enum
- Immutable once created
- Memory clearing capability for security
- Source discovery logic (environment → file hierarchy)

### T022: Implement find_encryption_key method
**File**: `lib/darkk/env_encryption.rb`
**Requirements**:
- Check DARKK_KEE environment variable first
- Search directory hierarchy for .kee files starting from current directory
- Return EncryptionKey object or nil
- Handle file permission errors gracefully
- Return structured response matching contract

### T028: Add env subcommand parser to CLI
**File**: `lib/darkk/cli.rb`
**Requirements**:
- Add 'env' case to existing command parser
- Route to appropriate subcommand (init, encrypt, decrypt, show)
- Preserve existing CLI structure and error handling
- Support global options (--help, --version, --format, --verbose)

## Notes
- [P] tasks target different files and can run independently
- All tests (T004-T018) must be written and FAIL before implementation starts
- Follow existing darkk patterns for CLI integration and structured responses
- Maintain backward compatibility - no breaking changes to existing functionality
- Use constitutional principles: library-first, CLI second, TDD enforced

## Validation Checklist
*GATE: Must be verified before task execution*

- [x] All 6 API methods have corresponding contract tests (T004-T009)
- [x] All 4 CLI commands have corresponding contract tests (T010-T013)
- [x] All 3 entities have model creation tasks (T019-T021)
- [x] All contract tests come before implementation (T004-T018 → T019-T034)
- [x] Parallel tasks target different files with no conflicts
- [x] Each task specifies exact file path
- [x] TDD ordering enforced: tests fail first, then implement