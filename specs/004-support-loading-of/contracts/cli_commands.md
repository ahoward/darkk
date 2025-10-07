# CLI Commands Contract

## Command: `darkk env`

### Subcommands

#### `darkk env init [options]`
**Purpose**: Initialize encryption for a new project

**Options**:
- `--key-file PATH`: Specify custom path for key file (default: .kee)
- `--force`: Overwrite existing key file
- `--format FORMAT`: Output format (json|text, default: text)

**Output (Success)**:
```json
{
  "status": "success",
  "data": {
    "key_file": "/absolute/path/to/.kee",
    "key_generated": true,
    "permissions_set": "600",
    "message": "Encryption initialized successfully"
  }
}
```

**Output (Error)**:
```json
{
  "status": "error",
  "errors": ["Key file already exists (use --force to overwrite)"],
  "data": {
    "existing_key_file": "/path/to/.kee"
  }
}
```

**Exit Codes**:
- 0: Success
- 1: Key file already exists (without --force)
- 2: File system error (permissions, disk space)

#### `darkk env encrypt <value> [options]`
**Purpose**: Encrypt a value for storage in dotenv files

**Parameters**:
- `<value>`: Plain text value to encrypt (or '-' for stdin)

**Options**:
- `--key KEY`: Use specific key instead of discovery
- `--format FORMAT`: Output format (json|text, default: text)

**Output (Success)**:
```json
{
  "status": "success",
  "data": {
    "encrypted_value": "enc://a1b2c3d4e5f6...",
    "algorithm": "aes-256-cbc",
    "key_source": "file"
  }
}
```

**Output (Error)**:
```json
{
  "status": "error",
  "errors": ["No encryption key found"],
  "data": {
    "recovery_suggestions": ["Run 'darkk env init' to create a key"]
  }
}
```

**Exit Codes**:
- 0: Success
- 1: No encryption key available
- 2: Encryption operation failed

#### `darkk env decrypt <encrypted_value> [options]`
**Purpose**: Decrypt an encrypted value for verification

**Parameters**:
- `<encrypted_value>`: Encrypted value in enc://... format (or '-' for stdin)

**Options**:
- `--key KEY`: Use specific key instead of discovery
- `--format FORMAT`: Output format (json|text, default: text)

**Output (Success)**:
```json
{
  "status": "success",
  "data": {
    "decrypted_value": "secret_password_123",
    "algorithm": "aes-256-cbc",
    "key_source": "file"
  }
}
```

**Output (Error)**:
```json
{
  "status": "error",
  "errors": ["Decryption failed - invalid key or corrupted data"],
  "data": {
    "encrypted_format": "enc://...",
    "key_available": true
  }
}
```

**Exit Codes**:
- 0: Success
- 1: No decryption key available
- 2: Decryption operation failed
- 3: Invalid encrypted value format

#### `darkk env show [options]`
**Purpose**: Display current encryption status and environment information

**Options**:
- `--include-values`: Show decrypted environment variable values (DANGEROUS)
- `--format FORMAT`: Output format (json|text, default: text)

**Output (Success)**:
```json
{
  "status": "success",
  "data": {
    "key": {
      "available": true,
      "source": "file",
      "file_path": "/project/.kee"
    },
    "environment": {
      "total_variables": 15,
      "encrypted_variables": 3,
      "decrypted_successfully": 3,
      "decryption_failures": 0
    },
    "dotenv_files": [
      {
        "path": "/project/.env",
        "loaded": true,
        "variables_count": 10,
        "encrypted_count": 2
      }
    ]
  }
}
```

**Exit Codes**:
- 0: Success
- 1: No encryption key available (warning state)

### Interactive Mode

#### Stdin Input Support
All commands support reading input from stdin when '-' is specified as value:

```bash
echo "secret_value" | darkk env encrypt -
cat encrypted.txt | darkk env decrypt -
```

#### TTY Detection
When running in interactive terminal:
- Prompt for confirmation on destructive operations
- Provide user-friendly progress indicators
- Use colored output for better readability

#### Non-TTY Mode
When running in scripts/CI:
- No interactive prompts
- JSON output for programmatic processing
- Structured error codes for automation

### Global Options

#### `--help`
Show command-specific help information

#### `--version`
Show darkk version information

#### `--verbose`
Enable verbose logging output to stderr

#### `--quiet`
Suppress all non-error output

### Error Handling

#### Structured Error Output
All errors include:
- Human-readable error message
- Error code for programmatic handling
- Recovery suggestions when applicable
- Context information for debugging

#### Logging
- All operations logged to stderr in structured format
- Sensitive values never logged
- Operation context included for debugging
- Log level respects global darkk configuration