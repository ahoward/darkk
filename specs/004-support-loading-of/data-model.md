# Data Model: Encrypted Environment Variable Support

## Core Entities

### EncryptionKey
**Purpose**: Represents cryptographic keys used for encryption/decryption operations

**Attributes**:
- `value` (String): Hexadecimal representation of the encryption key (64 characters)
- `file_path` (String, optional): Path to .kee file where key is stored
- `source` (Symbol): Source of key (:file, :environment, :generated)

**Validation Rules**:
- Key value must be exactly 64 hexadecimal characters
- File path must exist and be readable if specified
- Source must be one of: :file, :environment, :generated

**State Management**:
- Keys are immutable once loaded
- Key discovery follows hierarchical search pattern
- Keys are cleared from memory after use when possible

### EncryptedValue
**Purpose**: Represents an encrypted environment variable value with metadata

**Attributes**:
- `raw_value` (String): Original encrypted string from dotenv file (with enc:// prefix)
- `encrypted_data` (String): Hexadecimal encrypted content (without prefix)
- `decrypted_value` (String): Plain text value after decryption
- `key_used` (EncryptionKey): Key used for decryption
- `variable_name` (String): Environment variable name

**Validation Rules**:
- Raw value must start with "enc://"
- Encrypted data must be valid hexadecimal
- Decrypted value is set only after successful decryption
- Variable name must be valid environment variable name format

**State Transitions**:
1. **Created**: Raw encrypted value loaded from file
2. **Decrypting**: Decryption operation in progress
3. **Decrypted**: Successfully decrypted, plain text available
4. **Failed**: Decryption failed, error information available

### DotenvFile
**Purpose**: Represents a dotenv file containing both encrypted and plain environment variables

**Attributes**:
- `file_path` (String): Absolute path to dotenv file
- `variables` (Hash): All environment variables (String key => String value)
- `encrypted_variables` (Hash): Only encrypted variables (String key => EncryptedValue)
- `load_errors` (Array): Any errors encountered during loading
- `loaded_at` (Time): Timestamp when file was loaded

**Validation Rules**:
- File path must exist and be readable
- Variables hash contains all loaded environment variables
- Encrypted variables hash contains only those with enc:// prefix
- Load errors array contains structured error information

**Relationships**:
- Contains multiple EncryptedValue objects
- References EncryptionKey used for decryption
- May reference parent DotenvFile objects in hierarchical loading

## Data Flow

### Key Discovery Process
```
1. Check DARKK_KEE environment variable
   → If present: Create EncryptionKey with source=:environment
2. Search directory hierarchy for .kee files
   → Start from current directory
   → Check parent directories up to root
   → If found: Create EncryptionKey with source=:file, file_path set
3. If no key found: Return nil (graceful handling in application)
```

### Dotenv Loading Process
```
1. Load dotenv file using standard dotenv gem
   → Create DotenvFile object with all variables
2. Identify encrypted variables (enc:// prefix)
   → Create EncryptedValue objects for each
   → Add to encrypted_variables hash
3. For each EncryptedValue:
   → Attempt decryption using discovered EncryptionKey
   → Update state to :decrypted or :failed
   → Set ENV variable with decrypted value if successful
4. Log any decryption failures with structured error information
```

### Environment Variable Processing
```
1. Plain variables: Set directly in ENV
2. Encrypted variables:
   → Decrypt using available EncryptionKey
   → Set decrypted value in ENV
   → Original encrypted value never exposed to ENV
   → Log decryption operations for debugging
```

## Error Handling Model

### Key Discovery Errors
- **KeyNotFoundError**: No key found in environment or filesystem
- **KeyInvalidError**: Key format is invalid (not 64 hex characters)
- **KeyFileError**: .kee file exists but is not readable

### Decryption Errors
- **DecryptionFailedError**: Decryption operation failed (wrong key, corrupted data)
- **InvalidFormatError**: Encrypted value format is invalid
- **MissingKeyError**: No encryption key available for decryption

### File Loading Errors
- **DotenvFileError**: Dotenv file cannot be read or parsed
- **PartialLoadError**: Some variables loaded successfully, others failed

## Security Considerations

### Key Material Handling
- Keys stored as strings but cleared from memory when possible
- No key material in log files or error messages
- File permissions enforced for .kee files (600)

### Encrypted Value Storage
- Only encrypted form stored in dotenv files
- Plain text values only in running process memory
- No plain text values written to disk by this system

### Error Information
- Error messages contain no sensitive information
- Decryption failures logged without exposing key or plain text values
- Structured logging includes operation context without sensitive data