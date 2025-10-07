# spec constitution for the darkk system

## core principles

### i. library-first
every feature starts as a standalone library; libraries must be self-contained, independently testable, documented; clear purpose required - no organizational-only libraries

### ii. cli interface
every library exposes functionality via cli; text in/out protocol: stdin/args → stdout, errors → stderr; support json + human-readable formats

### iii. test-first (NON-NEGOTIABLE)
tdd mandatory: tests written → user approved → tests fail → then implement; red-green-refactor cycle strictly enforced

### iv. integration testing
focus areas requiring integration tests: new library contract tests, contract changes, inter-service communication, shared schemas

### v. observability
text i/o ensures debuggability; structured logging required


## additional constraints

- use ruby whenever possible, vanilla javascript otherwise
- prefer returning objects, {status:..., data:..., errors:...} instead of
  primatives
- instance methods should be implimented as stateless class/module level
  methods where possible to support simple testing w/o need to build an object
- a repl (./script/console) shoule exist to boot into the system
- system functionality should be 'simple' to test in the repl, or via cli
- prefer POD (plain ol data) to rich objects
- prefer assigning variables instead of chaining method calls
- use jsonl for all streams, including stdin/stdout/stderr, and logs
- all cli programs should log on stderr and produce meaningful input on stdout
- cli programs should use jsonl
- use the parallel gem to maximize the processing speed in all clis,
  auto-tuning the number of processing and threads automatically
- assume the ruby turso bindings for all db state management
- assume the ruby aws-sdk and s3 for all blob state management
- organize high level interfaces such as lib/s3.rb for logical subsystems
- next systems on a top-level object to assist repl and api deisgn.  eg.  `repl_prompt ~> darkk.namespace.subnamespace.method(...)`
- use minimal dependencies


technology stack requirements, compliance standards, deployment policies

## development workflow

... # TODO

## governance

constitution supersedes all other practices; amendments require documentation, approval, migration plan

all prs/reviews must verify compliance; complexity must be justified; use guidance file for runtime development guidance

**version**: 2.1.1 | **ratified**: 2025-06-13 | **last amended**: 2025-07-16
