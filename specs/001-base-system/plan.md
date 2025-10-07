# Implementation Plan: Darkk - Darkweb Scraper

**Branch**: `001-base-system` | **Date**: 2025-09-08 | **Spec**: [spec.md](./spec.md)
**Input**: Feature specification from `/specs/001-base-system/spec.md`

## Execution Flow (/plan command scope)
```
1. Load feature spec from Input path
    If not found: ERROR "No feature spec at {path}"
2. Fill Technical Context (scan for NEEDS CLARIFICATION)
    Detect Project Type from context (web=frontend+backend, mobile=app+api)
    Set Structure Decision based on project type
3. Evaluate Constitution Check section below
    If violations exist: Document in Complexity Tracking
    If no justification possible: ERROR "Simplify approach first"
    Update Progress Tracking: Initial Constitution Check
4. Execute Phase 0  research.md
    If NEEDS CLARIFICATION remain: ERROR "Resolve unknowns"
5. Execute Phase 1  contracts, data-model.md, quickstart.md, agent-specific template file (e.g., `CLAUDE.md` for Claude Code, `.github/copilot-instructions.md` for GitHub Copilot, or `GEMINI.md` for Gemini CLI).
6. Re-evaluate Constitution Check section
    If new violations: Refactor design, return to Phase 1
    Update Progress Tracking: Post-Design Constitution Check
7. Plan Phase 2  Describe task generation approach (DO NOT create tasks.md)
8. STOP - Ready for /tasks command
```

**IMPORTANT**: The /plan command STOPS at step 7. Phases 2-4 are executed by other commands:
- Phase 2: /tasks command creates tasks.md
- Phase 3-4: Implementation execution (manual or via tools)

## Summary
A highly efficient, simple darkweb scraper that connects through Tor to extract content from .onion sites. Based on research, we'll use Ruby with native Tor integration via SOCKS5 proxy, concurrent processing with threads/fibers, and modular architecture following constitutional principles.

## Technical Context
**Language/Version**: Ruby 3.2+  
**Primary Dependencies**: net/http (stdlib), socksify (Tor SOCKS5), nokogiri (HTML parsing), concurrent-ruby (threading)  
**Storage**: SQLite3 for metadata, filesystem for content  
**Testing**: RSpec with VCR for network tests  
**Target Platform**: Linux/macOS with Tor service  
**Project Type**: single - CLI tool with library components  
**Performance Goals**: 10+ concurrent connections, <2s per page baseline  
**Constraints**: <100MB memory per worker, respect Tor network limits  
**Scale/Scope**: Handle 100-1000 URLs per session

## Constitution Check
*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

**Simplicity**:
- Projects: 2 (darkk-lib, darkk-cli)
- Using framework directly? YES (net/http, no wrapper)
- Single data model? YES (ScrapedContent entity)
- Avoiding patterns? YES (no Repository/UoW)

**Architecture**:
- EVERY feature as library? YES
- Libraries listed: 
  - darkk-core: Tor connection, scraping logic
  - darkk-storage: SQLite persistence
  - darkk-parser: HTML extraction
- CLI per library: darkk (main CLI with --help/--version/--format)
- Library docs: llms.txt format planned? YES

**Testing (NON-NEGOTIABLE)**:
- RED-GREEN-Refactor cycle enforced? YES
- Git commits show tests before implementation? YES
- Order: ContractIntegrationE2EUnit strictly followed? YES
- Real dependencies used? YES (real Tor connection for integration tests)
- Integration tests for: new libraries, contract changes, shared schemas? YES
- FORBIDDEN: Implementation before test, skipping RED phase

**Observability**:
- Structured logging included? YES (JSON logs)
- Frontend logs  backend? N/A (CLI only)
- Error context sufficient? YES (URL, error type, retry count)

**Versioning**:
- Version number assigned? 0.1.0
- BUILD increments on every change? YES
- Breaking changes handled? YES (semantic versioning)

## Project Structure

### Documentation (this feature)
```
specs/001-base-system/
 plan.md              # This file (/plan command output)
 research.md          # Phase 0 output (/plan command)
 data-model.md        # Phase 1 output (/plan command)
 quickstart.md        # Phase 1 output (/plan command)
 contracts/           # Phase 1 output (/plan command)
 tasks.md             # Phase 2 output (/tasks command - NOT created by /plan)
```

### Source Code (repository root)
```
# Option 1: Single project (DEFAULT)
lib/
 darkk/
    version.rb
    tor_client.rb
    scraper.rb
    parser.rb
    storage.rb
    models/
        scraped_content.rb
 darkk.rb

bin/
 darkk

spec/
 contract/
 integration/
 unit/

config/
 darkk.yml.example
```

**Structure Decision**: Option 1 (Single project) - CLI tool with library components

## Phase 0: Outline & Research
1. **Extract unknowns from Technical Context** above:
   - Tor SOCKS5 proxy configuration in Ruby
   - Best practices for concurrent scraping through Tor
   - HTML parsing strategies for darkweb content
   - SQLite3 concurrent access patterns
   - Rate limiting for Tor network respect

2. **Generate and dispatch research agents**:
   ```
   Task: "Research Ruby Tor integration via SOCKS5 proxy"
   Task: "Find best practices for concurrent HTTP requests through Tor"
   Task: "Research HTML parsing strategies for potentially malformed content"
   Task: "Investigate SQLite3 concurrent write patterns in Ruby"
   Task: "Research Tor network etiquette and rate limiting"
   ```

3. **Consolidate findings** in `research.md` using format:
   - Decision: [what was chosen]
   - Rationale: [why chosen]
   - Alternatives considered: [what else evaluated]

**Output**: research.md with all technical decisions documented

## Phase 1: Design & Contracts
*Prerequisites: research.md complete*

1. **Extract entities from feature spec**  `data-model.md`:
   - ScrapedContent: URL, content, metadata, timestamp, status
   - Session: Configuration, targets, results
   - ScrapeResult: Success/failure status, error details

2. **Generate API contracts** from functional requirements:
   - CLI interface contract (command structure)
   - Library API contract (public methods)
   - Configuration schema (YAML format)
   - Output formats (JSON, CSV, SQLite)

3. **Generate contract tests** from contracts:
   - CLI argument parsing tests
   - Library API interface tests
   - Configuration validation tests
   - Output format tests

4. **Extract test scenarios** from user stories:
   - Single URL scraping scenario
   - Batch scraping with retries
   - Connection failure handling
   - Rate limiting compliance

5. **Update agent file incrementally** (O(1) operation):
   - Run `/scripts/update-agent-context.sh claude`
   - Add Ruby, Tor, SQLite3 context
   - Update recent changes
   - Keep under 150 lines

**Output**: data-model.md, /contracts/*, failing tests, quickstart.md, CLAUDE.md

## Phase 2: Task Planning Approach
*This section describes what the /tasks command will do - DO NOT execute during /plan*

**Task Generation Strategy**:
- Load `/templates/tasks-template.md` as base
- Generate tasks from Phase 1 design docs
- Each model  model creation task [P]
- Each CLI command  implementation task
- Each library module  module task [P]
- Integration tests for Tor connection
- E2E tests for full scraping flow

**Ordering Strategy**:
- TDD order: Tests before implementation
- Dependency order: Models  Storage  Parser  Scraper  CLI
- Mark [P] for parallel execution

**Estimated Output**: 20-25 numbered, ordered tasks in tasks.md

**IMPORTANT**: This phase is executed by the /tasks command, NOT by /plan

## Phase 3+: Future Implementation
*These phases are beyond the scope of the /plan command*

**Phase 3**: Task execution (/tasks command creates tasks.md)  
**Phase 4**: Implementation (execute tasks.md following constitutional principles)  
**Phase 5**: Validation (run tests, execute quickstart.md, performance validation)

## Complexity Tracking
*No violations - design follows constitutional principles*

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
- [x] All NEEDS CLARIFICATION resolved (made decisions)
- [x] Complexity deviations documented (none)

---
*Based on Constitution v2.1.1 - See `/memory/constitution.md`*