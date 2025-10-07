# Implementation Plan: Web Crawling System

**Branch**: `005-darkk-must-support` | **Date**: 2025-01-24 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `/home/drawohara/gh/ahoward/darkk/specs/005-darkk-must-support/spec.md`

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
Implement a link-following web crawler for darkk that efficiently scrapes multiple onion URLs in parallel. The crawler must support configurable limits on breadth (links per page), depth (hops from seed), time duration, and total URL count to prevent runaway crawls. System will maintain link relationships and provide progress reporting during active crawl sessions.

## Technical Context
**Language/Version**: Ruby 3.2+ (existing codebase)
**Primary Dependencies**: Existing darkk gems (socksify, nokogiri, concurrent-ruby, parallel)
**Storage**: SQLite3 with WAL mode (existing database structure)
**Testing**: RSpec (existing test framework)
**Target Platform**: Linux server (Tor integration required)
**Project Type**: single (CLI tool with library backend)
**Performance Goals**: Process 100+ URLs concurrently with configurable parallelism
**Constraints**: [NEEDS CLARIFICATION: What constitutes a "link" - all href attributes, specific domains, onion sites only?]
**Scale/Scope**: Support crawls up to 10k URLs with depth limits up to 10 levels

**Specification Clarifications Needed**:
- Link extraction rules (all href vs filtered by domain/protocol)
- Breadth limiting behavior (per-page vs per-domain vs per-crawl-session)
- robots.txt compliance for onion sites
- Priority rules when breadth limits exceeded

## Constitution Check
*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

**Simplicity**:
- Projects: 1 (single CLI tool with crawler library)
- Using framework directly? YES (direct use of existing darkk components)
- Single data model? YES (extend existing scraped_content, content_relationships)
- Avoiding patterns? YES (direct database access, no unnecessary abstraction)

**Architecture**:
- EVERY feature as library? YES (Darkk::Crawler library with CLI interface)
- Libraries listed: [Darkk::Crawler - link-following crawler with configurable limits]
- CLI per library: YES [darkk crawl --depth N --breadth N --time N --max-urls N]
- Library docs: YES (update CLAUDE.md with crawler functionality)

**Testing (NON-NEGOTIABLE)**:
- RED-GREEN-Refactor cycle enforced? YES (tests written first, must fail before implementation)
- Git commits show tests before implementation? YES (contract tests → integration tests → implementation)
- Order: Contract→Integration→E2E→Unit strictly followed? YES
- Real dependencies used? YES (actual Tor connections, real SQLite database)
- Integration tests for: new crawler library, new CLI commands, database schema changes
- FORBIDDEN: Implementation before test, skipping RED phase

**Observability**:
- Structured logging included? YES (JSONL format for crawler progress, errors)
- Frontend logs → backend? N/A (CLI only)
- Error context sufficient? YES (crawl session context, URL context)

**Versioning**:
- Version number assigned? YES (increment from current 0.4.x to 0.5.0)
- BUILD increments on every change? YES
- Breaking changes handled? YES (new CLI commands, backward compatible)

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

**Structure Decision**: Option 1 (Single project) - CLI tool with library backend, fits existing darkk architecture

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
- Database migration tasks: Create crawl_sessions, crawl_targets tables [P]
- Model creation tasks: CrawlSession, CrawlTarget, enhanced LinkRelationship [P]
- CLI contract tests: darkk crawl command interface validation [P]
- Library contract tests: Darkk::Crawler public API validation [P]
- Core component tasks: Worker, Queue, LinkExtractor, Session classes
- Integration test tasks: End-to-end crawling scenarios with real Tor
- CLI implementation: argument parsing, progress display, session management
- Implementation tasks to make all tests pass

**Ordering Strategy**:
- TDD order: Tests before implementation (NON-NEGOTIABLE)
- Database migrations → Models → Library components → CLI → Integration
- Mark [P] for parallel execution (independent files/components)
- Each test must fail before implementation begins

**Estimated Output**: 30-35 numbered, ordered tasks in tasks.md
- Database tasks: 3 tasks (migrations)
- Model tasks: 4 tasks (CrawlSession, CrawlTarget, LinkRelationship, validation)
- Library tasks: 8 tasks (core crawler components)
- CLI tasks: 6 tasks (argument parsing, commands, output formatting)
- Test tasks: 12 tasks (contract, integration, unit tests)
- Integration tasks: 4 tasks (storage integration, existing components)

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
- [x] Complexity deviations documented

---
*Based on Constitution v2.1.1 - See `/memory/constitution.md`*