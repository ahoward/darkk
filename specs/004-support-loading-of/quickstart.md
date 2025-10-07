# Quickstart: Encrypted Environment Variables

## 5-Minute Setup Guide

### Step 1: Initialize Encryption
```bash
cd /path/to/your/project
darkk env init
```

Expected output:
```
✓ Generated encryption key
✓ Saved to .kee (permissions: 600)
✓ Encryption initialized successfully
```

### Step 2: Encrypt Sensitive Values
```bash
# Encrypt a database password
darkk env encrypt "super_secret_db_password"
# Output: enc://a1b2c3d4e5f67890abcdef1234567890...

# Encrypt an API key interactively
darkk env encrypt -
# Prompt: Enter value: [type your API key]
# Output: enc://fedcba0987654321abcdef...
```

### Step 3: Add to Dotenv File
Create or edit your `.env` file:
```env
# Regular environment variables
APP_NAME=darkk
DEBUG=true

# Encrypted values (use output from step 2)
DATABASE_PASSWORD=enc://a1b2c3d4e5f67890abcdef1234567890...
API_KEY=enc://fedcba0987654321abcdef...
WEBHOOK_SECRET=enc://1234567890abcdef...
```

### Step 4: Load in Your Application
```ruby
require 'darkk/env_encryption'

# Load dotenv with automatic decryption
Darkk::EnvEncryption.load_encrypted_dotenv

# Access environment variables normally
puts ENV['DATABASE_PASSWORD']  # => "super_secret_db_password" (decrypted)
puts ENV['API_KEY']           # => "your_actual_api_key" (decrypted)
```

### Step 5: Verify Everything Works
```bash
# Check encryption status
darkk env show

# Decrypt a value to verify it's correct
darkk env decrypt "enc://a1b2c3d4e5f67890abcdef1234567890..."
# Output: super_secret_db_password
```

## Common Workflows

### Adding a New Secret
```bash
# 1. Encrypt the new value
NEW_SECRET=$(darkk env encrypt "my_new_secret_value")

# 2. Add to .env file
echo "NEW_SECRET=${NEW_SECRET}" >> .env

# 3. Verify it works
darkk env show
```

### Team Setup (Sharing Keys)
```bash
# Developer 1: Share the key file securely
# (Never commit .kee to version control!)

# Developer 2: Receive .kee file and place in project
cp ~/secure-transfer/.kee /path/to/project/.kee
chmod 600 .kee

# Developer 2: Verify it works
darkk env show
```

### CI/CD Setup
```bash
# Set encryption key as environment variable in CI
export DARKK_KEE="64char_hex_key_from_kee_file"

# Your application will automatically use the key
darkk env show  # Should show "source: environment"
```

## Testing the Integration

### Manual Validation
1. **Key Discovery Test**:
   ```bash
   darkk env show
   # Should show key available with source (file/environment)
   ```

2. **Encryption Round-trip Test**:
   ```bash
   ENCRYPTED=$(darkk env encrypt "test_value")
   DECRYPTED=$(darkk env decrypt "$ENCRYPTED")
   echo $DECRYPTED  # Should output: test_value
   ```

3. **Dotenv Loading Test**:
   Create test `.env`:
   ```env
   TEST_PLAIN=plain_value
   TEST_ENCRYPTED=$(darkk env encrypt "encrypted_value")
   ```

   Run Ruby test:
   ```ruby
   require 'darkk/env_encryption'
   Darkk::EnvEncryption.load_encrypted_dotenv(['.env'])

   puts ENV['TEST_PLAIN']     # => plain_value
   puts ENV['TEST_ENCRYPTED'] # => encrypted_value
   ```

### Automated Test Script
Save as `test_env_encryption.rb`:
```ruby
#!/usr/bin/env ruby
require 'darkk/env_encryption'
require 'tempfile'

# Test 1: Key generation and discovery
puts "Test 1: Key generation..."
result = Darkk::EnvEncryption.generate_key
raise "Key generation failed" unless result[:status] == 'success'
puts "✓ Key generated"

# Test 2: Encryption/decryption
puts "Test 2: Encrypt/decrypt..."
test_value = "secret_test_value_#{rand(1000)}"
encrypted = Darkk::EnvEncryption.encrypt_value(test_value)
decrypted = Darkk::EnvEncryption.decrypt_value(encrypted[:data][:encrypted_value])
raise "Decrypt failed" unless decrypted[:data][:decrypted_value] == test_value
puts "✓ Encryption round-trip successful"

# Test 3: Dotenv loading
puts "Test 3: Dotenv loading..."
Tempfile.create(['test_env', '.env']) do |file|
  file.write("TEST_VAR=#{encrypted[:data][:encrypted_value]}\n")
  file.flush

  result = Darkk::EnvEncryption.load_encrypted_dotenv([file.path])
  raise "Dotenv loading failed" unless result[:status] == 'success'
  raise "Variable not decrypted" unless ENV['TEST_VAR'] == test_value
end
puts "✓ Dotenv loading successful"

puts "\nAll tests passed! 🎉"
```

Run with: `ruby test_env_encryption.rb`

## Troubleshooting

### Common Issues

**"No encryption key found"**
```bash
# Solution: Initialize encryption
darkk env init
```

**"Decryption failed"**
```bash
# Check if key is correct
darkk env show

# Verify encrypted value format
echo "enc://..." | darkk env decrypt -
```

**"Permission denied on .kee file"**
```bash
# Fix permissions
chmod 600 .kee
```

### Debug Mode
```bash
# Enable verbose logging
darkk --verbose env show
darkk --verbose env encrypt "test"
```

### Security Checklist
- [ ] `.kee` file is not committed to version control
- [ ] `.kee` file has 600 permissions (owner read/write only)
- [ ] Encrypted values in `.env` files are safe to commit
- [ ] Team members receive `.kee` file through secure channels
- [ ] CI/CD uses environment variable for key (not file)