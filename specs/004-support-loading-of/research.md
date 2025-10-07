# Phase 0 Research: Encrypted Environment Variable Support

## Research Questions from Specification

### 1. Dotenv File Location Strategy
**Question**: Which specific dotenv file locations should be supported?

**Decision**: Support hierarchical discovery similar to key discovery
- Current directory (.env)
- Parent directories up to repository root
- Support multiple dotenv files (.env, .env.local, .env.development, etc.)

**Rationale**:
- Matches existing patterns in darkk project
- Follows dotenv gem conventions
- Enables flexible project structures
- Consistent with EnvKee reference implementation's key discovery

**Alternatives considered**:
- Current directory only: Too restrictive for complex project structures
- Global system locations: Security risk and complexity

### 2. Encryption Key Management
**Question**: Should encryption keys be generated automatically or manually?

**Decision**: Support both automatic and manual key generation
- `darkk env init` generates key automatically
- Manual key setting via DARKK_KEE environment variable
- Hierarchical key discovery (.kee files in directory tree)

**Rationale**:
- Automatic generation reduces friction for new projects
- Manual setting supports CI/CD and deployment scenarios
- Hierarchical discovery enables project-specific keys
- Mirrors EnvKee reference implementation approach

**Alternatives considered**:
- Automatic only: Insufficient for production deployments
- Manual only: Creates friction for development workflows

### 3. Error Handling Strategy
**Question**: What happens if encryption key is missing or invalid?

**Decision**: Graceful degradation with clear error messages
- Missing key: Clear error message with instructions to run `darkk env init`
- Invalid key: Error message with key validation details
- Corrupted encrypted values: Skip with warning, continue processing other variables
- Log all encryption-related errors to stderr with structured format

**Rationale**:
- Follows darkk's fail-safe operation principle
- Provides actionable error messages for users
- Maintains system stability when encryption fails
- Supports debugging with structured logging

**Alternatives considered**:
- Hard failure on any error: Too disruptive for development workflows
- Silent failure: Difficult to debug and potentially insecure

### 4. Encryption Algorithm Support
**Question**: Which encryption algorithms - AES-256-CBC only or multiple options?

**Decision**: AES-256-CBC only for initial implementation
- Standard AES-256-CBC encryption (matching EnvKee reference)
- Fixed algorithm reduces complexity and attack surface
- Future versions can add algorithm negotiation if needed

**Rationale**:
- AES-256-CBC is industry standard and well-tested
- OpenSSL built-in support in Ruby
- Simplifies implementation and reduces complexity
- Matches EnvKee reference implementation exactly
- Algorithm agility can be added later without breaking changes

**Alternatives considered**:
- Multiple algorithms: Adds complexity without clear benefit for initial version
- Modern algorithms (ChaCha20-Poly1305): Not available in all Ruby OpenSSL builds

## Technology Research

### Ruby dotenv Integration
**Best Practices**:
- Use dotenv gem's standard loading mechanisms
- Extend with post-processing for encrypted values
- Maintain compatibility with existing dotenv workflows
- Support all standard dotenv file naming conventions

**Integration Points**:
- Hook into dotenv loading process after file parsing
- Decrypt `enc://` prefixed values before setting environment variables
- Preserve original dotenv error handling and logging

### OpenSSL Ruby Integration
**Security Considerations**:
- Use secure random key generation (SecureRandom.hex)
- Proper key derivation and storage
- Constant-time operations where possible
- Clear sensitive data from memory when possible

**Implementation Details**:
- OpenSSL::Cipher for AES-256-CBC operations
- Hexadecimal encoding for encrypted values (human-readable)
- Consistent with EnvKee's encryption format

### CLI Integration with darkk
**Command Structure**:
- Extend existing darkk CLI with `env` subcommand
- Follow darkk's existing CLI patterns and conventions
- Support --help, --version, --format flags consistently
- JSON and human-readable output formats

**Error Handling**:
- Use darkk's existing error reporting mechanisms
- Structured logging to stderr
- Exit codes consistent with darkk conventions

## Dependencies Analysis

### Primary Dependencies
- **dotenv gem**: Well-established, stable, minimal dependencies
- **OpenSSL**: Built into Ruby standard library, no additional dependencies
- **SecureRandom**: Built into Ruby standard library

### No Additional External Dependencies Required
All required functionality available in Ruby standard library and existing darkk dependencies.

## Integration Requirements

### Backward Compatibility
- Existing dotenv files work without modification
- Existing darkk configuration loading remains unchanged
- New functionality is purely additive

### Performance Impact
- Encryption/decryption operations: <10ms for typical values
- Key discovery: <5ms for typical directory trees
- Minimal impact on application startup time
- No performance impact when encryption features not used

## Security Considerations

### Key Storage
- `.kee` files with appropriate file permissions (600)
- Keys stored as hexadecimal strings (64 characters for 32-byte keys)
- No keys stored in application code or configuration

### Encryption Format
- `enc://` prefix clearly identifies encrypted values
- Hexadecimal encoding for safe storage in text files
- No metadata leakage in encrypted format

### Attack Surface
- Limited to local filesystem access
- No network communication for encryption operations
- Minimal code complexity reduces vulnerability surface