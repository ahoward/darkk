# Implementation Plan: Encrypted Environment Variable Support

**Branch**: `004-support-loading-of` | **Date**: 2025-01-24 | **Spec**: [spec.md](./spec.md)
**Input**: Feature specification from `/home/drawohara/gh/ahoward/darkk/specs/004-support-loading-of/spec.md`

## Execution Flow (/plan command scope)
```
1. Load feature spec from Input path
   → If not found: ERROR "No feature spec at {path}"
2. Fill Technical Context (scan for NEEDS CLARIFICATION)
   → Detect Project Type from context (web=frontend+backend, mobile=app+api)
   → Set Structure Decision based on project type
3. Evaluate Constitution Check section below
   → If violations exist: Document in Complexity Tracking
   → If no justification possible: ERROR "Simplify approach first"
   → Update Progress Tracking: Initial Constitution Check
4. Execute Phase 0 → research.md
   → If NEEDS CLARIFICATION remain: ERROR "Resolve unknowns"
5. Execute Phase 1 → contracts, data-model.md, quickstart.md, agent-specific template file (e.g., `CLAUDE.md` for Claude Code, `.github/copilot-instructions.md` for GitHub Copilot, or `GEMINI.md` for Gemini CLI).
6. Re-evaluate Constitution Check section
   → If new violations: Refactor design, return to Phase 1
   → Update Progress Tracking: Post-Design Constitution Check
7. Plan Phase 2 → Describe task generation approach (DO NOT create tasks.md)
8. STOP - Ready for /tasks command
```

**IMPORTANT**: The /plan command STOPS at step 7. Phases 2-4 are executed by other commands:
- Phase 2: /tasks command creates tasks.md
- Phase 3-4: Implementation execution (manual or via tools)

## Summary
Implement encrypted environment variable support for darkk, enabling secure storage of sensitive configuration values in dotenv files. This feature provides both library functionality for automatic decryption of `enc://` prefixed values and CLI commands for key management and value encryption/decryption operations. Based on EnvKee reference implementation using AES-256-CBC encryption.

## Technical Context
**Language/Version**: Ruby 3.2+ (consistent with existing darkk codebase)
**Primary Dependencies**: dotenv gem, OpenSSL (built-in), SecureRandom (built-in)
**Storage**: Filesystem (.kee files for keys, .env files for encrypted values)
**Testing**: RSpec (consistent with existing darkk test framework)
**Target Platform**: Linux/macOS development environments
**Project Type**: single (library + CLI extension to existing darkk project)
**Performance Goals**: Encryption/decryption operations <10ms for typical environment variable sizes
**Constraints**: Backward compatibility with existing darkk configuration, secure key storage, fail-safe operation
**Scale/Scope**: Small to medium projects with 10-100 environment variables, single-user development environments

## Constitution Check
*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

**Simplicity**:
- Projects: 1 (extending existing darkk project with new library/CLI features)
- Using framework directly? (yes - direct OpenSSL and dotenv usage)
- Single data model? (yes - simple Key, EncryptedValue entities without DTOs)
- Avoiding patterns? (yes - direct encryption/decryption, no complex abstractions)

**Architecture**:
- EVERY feature as library? (yes - lib/darkk/env_encryption.rb)
- Libraries listed: EnvEncryption (key management, encryption/decryption, dotenv loading)
- CLI per library: darkk env [init|encrypt|decrypt|show] commands with --help/--version/--format
- Library docs: llms.txt format planned (yes)

**Testing (NON-NEGOTIABLE)**:
- RED-GREEN-Refactor cycle enforced? (yes - tests written first, must fail, then implement)
- Git commits show tests before implementation? (yes - constitutional requirement)
- Order: Contract→Integration→E2E→Unit strictly followed? (yes)
- Real dependencies used? (yes - actual filesystem operations, real OpenSSL)
- Integration tests for: new libraries, contract changes, shared schemas? (yes - env loading integration tests)
- FORBIDDEN: Implementation before test, skipping RED phase (acknowledged and enforced)

**Observability**:
- Structured logging included? (yes - error logging for encryption failures, key discovery)
- Frontend logs → backend? (N/A - CLI tool)
- Error context sufficient? (yes - detailed error messages for key/encryption failures)

**Versioning**:
- Version number assigned? (extends existing darkk versioning)
- BUILD increments on every change? (follows darkk project versioning)
- Breaking changes handled? (backward compatible - only adds functionality)

## Project Structure

### Documentation (this feature)
```
specs/[###-feature]/
├── plan.md              # This file (/plan command output)
├── research.md          # Phase 0 output (/plan command)
├── data-model.md        # Phase 1 output (/plan command)
├── quickstart.md        # Phase 1 output (/plan command)
├── contracts/           # Phase 1 output (/plan command)
└── tasks.md             # Phase 2 output (/tasks command - NOT created by /plan)
```

### Source Code (repository root)
```
# Option 1: Single project (DEFAULT)
src/
├── models/
├── services/
├── cli/
└── lib/

tests/
├── contract/
├── integration/
└── unit/

# Option 2: Web application (when "frontend" + "backend" detected)
backend/
├── src/
│   ├── models/
│   ├── services/
│   └── api/
└── tests/

frontend/
├── src/
│   ├── components/
│   ├── pages/
│   └── services/
└── tests/

# Option 3: Mobile + API (when "iOS/Android" detected)
api/
└── [same as backend above]

ios/ or android/
└── [platform-specific structure]
```

**Structure Decision**: Option 1 (Single project) - extending existing darkk library structure

## Phase 0: Outline & Research
1. **Extract unknowns from Technical Context** above:
   - For each NEEDS CLARIFICATION → research task
   - For each dependency → best practices task
   - For each integration → patterns task

2. **Generate and dispatch research agents**:
   ```
   For each unknown in Technical Context:
     Task: "Research {unknown} for {feature context}"
   For each technology choice:
     Task: "Find best practices for {tech} in {domain}"
   ```

3. **Consolidate findings** in `research.md` using format:
   - Decision: [what was chosen]
   - Rationale: [why chosen]
   - Alternatives considered: [what else evaluated]

**Output**: research.md with all NEEDS CLARIFICATION resolved

## Phase 1: Design & Contracts
*Prerequisites: research.md complete*

1. **Extract entities from feature spec** → `data-model.md`:
   - Entity name, fields, relationships
   - Validation rules from requirements
   - State transitions if applicable

2. **Generate API contracts** from functional requirements:
   - For each user action → endpoint
   - Use standard REST/GraphQL patterns
   - Output OpenAPI/GraphQL schema to `/contracts/`

3. **Generate contract tests** from contracts:
   - One test file per endpoint
   - Assert request/response schemas
   - Tests must fail (no implementation yet)

4. **Extract test scenarios** from user stories:
   - Each story → integration test scenario
   - Quickstart test = story validation steps

5. **Update agent file incrementally** (O(1) operation):
   - Run `/scripts/update-agent-context.sh [claude|gemini|copilot]` for your AI assistant
   - If exists: Add only NEW tech from current plan
   - Preserve manual additions between markers
   - Update recent changes (keep last 3)
   - Keep under 150 lines for token efficiency
   - Output to repository root

**Output**: data-model.md, /contracts/*, failing tests, quickstart.md, agent-specific file

## Phase 2: Task Planning Approach
*This section describes what the /tasks command will do - DO NOT execute during /plan*

**Task Generation Strategy**:
- Load `/templates/tasks-template.md` as base
- Generate tasks from Phase 1 design docs (contracts, data model, quickstart)
- Contract tests for EnvEncryption API (6 methods) → 6 contract test tasks [P]
- CLI contract tests (4 subcommands) → 4 CLI test tasks [P]
- Data model entities (3 entities) → 3 model creation tasks [P]
- Integration tests from user stories (4 scenarios) → 4 integration test tasks
- Implementation tasks to make all tests pass
- Documentation and examples completion

**Ordering Strategy**:
- Phase 1: Contract tests (must fail first) - RED phase
- Phase 2: Data model implementation (core entities)
- Phase 3: Library implementation (encryption/decryption logic)
- Phase 4: CLI implementation (command handlers)
- Phase 5: Integration tests (dotenv loading, key discovery)
- Phase 6: Documentation and quickstart validation
- Mark [P] for parallel execution where dependencies don't exist

**Expected Task Categories**:
1. **Contract Tests (6-8 tasks)**: API method contracts, CLI command contracts
2. **Data Models (3-4 tasks)**: EncryptionKey, EncryptedValue, DotenvFile classes
3. **Core Library (5-7 tasks)**: Encryption, decryption, key management, dotenv loading
4. **CLI Integration (4-5 tasks)**: Command parsing, output formatting, error handling
5. **Integration Tests (4-6 tasks)**: End-to-end workflows, error scenarios
6. **Documentation (2-3 tasks)**: API docs, examples, quickstart validation

**Estimated Output**: 24-33 numbered, ordered tasks in tasks.md

**Constitutional Compliance**:
- Every task follows TDD: test first (RED), implement (GREEN), refactor
- Contract tests created before any implementation
- Integration tests use real filesystem operations (no mocks for file I/O)
- All tasks create library functionality first, CLI second

**IMPORTANT**: This phase is executed by the /tasks command, NOT by /plan

## Phase 3+: Future Implementation
*These phases are beyond the scope of the /plan command*

**Phase 3**: Task execution (/tasks command creates tasks.md)  
**Phase 4**: Implementation (execute tasks.md following constitutional principles)  
**Phase 5**: Validation (run tests, execute quickstart.md, performance validation)

## Complexity Tracking
*Fill ONLY if Constitution Check has violations that must be justified*

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| [e.g., 4th project] | [current need] | [why 3 projects insufficient] |
| [e.g., Repository pattern] | [specific problem] | [why direct DB access insufficient] |


## Progress Tracking
*This checklist is updated during execution flow*

**Phase Status**:
- [x] Phase 0: Research complete (/plan command)
- [x] Phase 1: Design complete (/plan command)
- [x] Phase 2: Task planning complete (/plan command - describe approach only)
- [ ] Phase 3: Tasks generated (/tasks command)
- [ ] Phase 4: Implementation complete
- [ ] Phase 5: Validation passed

**Gate Status**:
- [x] Initial Constitution Check: PASS
- [x] Post-Design Constitution Check: PASS
- [x] All NEEDS CLARIFICATION resolved
- [ ] Complexity deviations documented (None required)

---
*Based on Constitution v2.1.1 - See `/memory/constitution.md`*