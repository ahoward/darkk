# EnvEncryption Library API Contract

## Module: Darkk::EnvEncryption

### Public Methods

#### `load_encrypted_dotenv(file_paths: [])`
**Purpose**: Load dotenv files with automatic decryption of encrypted values

**Parameters**:
- `file_paths` (Array<String>, optional): Specific dotenv file paths to load
  - Default: ['.env', '.env.local'] in hierarchical search

**Returns**:
```ruby
{
  status: 'success' | 'partial' | 'error',
  data: {
    loaded_files: Array<String>,      # Successfully loaded file paths
    variables_loaded: Integer,         # Total variables loaded
    encrypted_count: Integer,          # Number of encrypted variables processed
    decrypted_count: Integer,         # Number successfully decrypted
    errors: Array<Hash>               # Structured error information
  },
  errors: Array<String>               # Human-readable error messages
}
```

**Errors**:
- Dotenv file not found or not readable
- Encryption key not found
- Decryption failures for specific variables

#### `find_encryption_key()`
**Purpose**: Discover and load encryption key from environment or filesystem

**Parameters**: None

**Returns**:
```ruby
{
  status: 'success' | 'error',
  data: {
    key_present: Boolean,
    key_source: 'environment' | 'file' | null,
    file_path: String | null,         # Path to .kee file if key_source == 'file'
    discovered_at: String             # ISO8601 timestamp
  },
  errors: Array<String>
}
```

**Errors**:
- No key found in environment or filesystem
- Key file exists but is not readable
- Key format is invalid

#### `encrypt_value(plain_text, key: nil)`
**Purpose**: Encrypt a plain text value for storage in dotenv files

**Parameters**:
- `plain_text` (String): Value to encrypt
- `key` (String, optional): Encryption key (discovers automatically if not provided)

**Returns**:
```ruby
{
  status: 'success' | 'error',
  data: {
    encrypted_value: String,          # Full enc://... format for dotenv files
    encrypted_data: String,           # Hex-encoded encrypted content only
    algorithm: String,                # 'aes-256-cbc'
    key_source: String               # Source of encryption key used
  },
  errors: Array<String>
}
```

**Errors**:
- Plain text is empty or nil
- Encryption key not available
- Encryption operation failed

#### `decrypt_value(encrypted_value, key: nil)`
**Purpose**: Decrypt an encrypted value from dotenv format

**Parameters**:
- `encrypted_value` (String): Encrypted value in enc://... format
- `key` (String, optional): Decryption key (discovers automatically if not provided)

**Returns**:
```ruby
{
  status: 'success' | 'error',
  data: {
    decrypted_value: String,          # Plain text value
    algorithm: String,                # 'aes-256-cbc'
    key_source: String               # Source of decryption key used
  },
  errors: Array<String>
}
```

**Errors**:
- Encrypted value format is invalid
- Decryption key not available
- Decryption operation failed

#### `generate_key()`
**Purpose**: Generate a new encryption key for project initialization

**Parameters**: None

**Returns**:
```ruby
{
  status: 'success' | 'error',
  data: {
    key: String,                      # 64-character hex key
    algorithm: String,                # 'aes-256-cbc'
    generated_at: String              # ISO8601 timestamp
  },
  errors: Array<String>
}
```

**Errors**:
- Key generation failed (extremely rare)

#### `save_key_to_file(key, file_path: '.kee')`
**Purpose**: Save encryption key to filesystem with appropriate permissions

**Parameters**:
- `key` (String): 64-character hex encryption key
- `file_path` (String, optional): Path for key file (default: '.kee')

**Returns**:
```ruby
{
  status: 'success' | 'error',
  data: {
    file_path: String,                # Absolute path where key was saved
    permissions: String,              # File permissions set (e.g., '600')
    saved_at: String                  # ISO8601 timestamp
  },
  errors: Array<String>
}
```

**Errors**:
- File path not writable
- Permission setting failed
- Disk write error

### Configuration

#### Environment Variables
- `DARKK_KEE`: Override encryption key (for CI/CD environments)

#### File Locations
- `.kee`: Encryption key file (searched hierarchically)
- `.env`, `.env.local`, etc.: Dotenv files with encrypted values

#### Error Codes
- `KEY_NOT_FOUND`: No encryption key available
- `KEY_INVALID`: Key format is invalid
- `DECRYPT_FAILED`: Decryption operation failed
- `ENCRYPT_FAILED`: Encryption operation failed
- `FILE_ERROR`: File system operation failed