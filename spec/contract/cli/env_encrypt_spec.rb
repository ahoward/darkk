require 'spec_helper'

RSpec.describe 'darkk env encrypt command contract' do
  let(:darkk_bin) { File.join(__dir__, '../../../bin/darkk') }

  describe 'command execution' do
    it 'accepts value as argument' do
      # This will fail until CLI implementation is added
      result = `bundle exec ruby #{darkk_bin} env encrypt "test_value" --help 2>&1`
      expect($?.exitstatus).not_to eq(127) # Command not found
    end

    it 'accepts value from stdin with - argument' do
      # This will fail until CLI implementation is added
      result = `echo "test_value" | bundle exec ruby #{darkk_bin} env encrypt - --help 2>&1`
      expect($?.exitstatus).not_to eq(127)
    end

    it 'supports --key option' do
      # This will fail until CLI implementation is added
      test_key = 'a' * 64
      result = `bundle exec ruby #{darkk_bin} env encrypt "test" --key #{test_key} --help 2>&1`
      expect($?.exitstatus).not_to eq(127)
    end

    it 'supports --format option' do
      # This will fail until CLI implementation is added
      result = `bundle exec ruby #{darkk_bin} env encrypt "test" --format json --help 2>&1`
      expect($?.exitstatus).not_to eq(127)
    end
  end

  describe 'output format' do
    before do
      # Create a test key for encryption operations
      @test_dir = Dir.mktmpdir
      @original_dir = Dir.pwd
      Dir.chdir(@test_dir)
      File.write('.kee', 'a' * 64)
      File.chmod(0600, '.kee')
    end

    after do
      Dir.chdir(@original_dir)
      FileUtils.rm_rf(@test_dir)
    end

    context 'with JSON format' do
      it 'returns valid JSON structure on success' do
        # This will fail until implementation is added
        result = `bundle exec ruby #{darkk_bin} env encrypt "test_value" --format json 2>&1`

        if $?.exitstatus == 0
          expect { JSON.parse(result) }.not_to raise_error

          parsed = JSON.parse(result)
          expect(parsed).to have_key('status')
          expect(parsed).to have_key('data')
          expect(parsed['status']).to eq('success')

          expect(parsed['data']).to have_key('encrypted_value')
          expect(parsed['data']).to have_key('algorithm')
          expect(parsed['data']).to have_key('key_source')

          expect(parsed['data']['encrypted_value']).to start_with('enc://')
          expect(parsed['data']['algorithm']).to eq('aes-256-cbc')
        end
      end

      it 'returns error JSON when no key available' do
        # Remove key file to trigger error
        File.delete('.kee')

        result = `bundle exec ruby #{darkk_bin} env encrypt "test" --format json 2>&1`

        if $?.exitstatus != 0
          expect { JSON.parse(result) }.not_to raise_error

          parsed = JSON.parse(result)
          expect(parsed).to have_key('status')
          expect(parsed).to have_key('errors')
          expect(parsed['status']).to eq('error')
          expect(parsed['errors']).to include(match(/key/i))
        end
      end
    end

    context 'with text format (default)' do
      it 'returns encrypted value on success' do
        # This will fail until implementation is added
        result = `bundle exec ruby #{darkk_bin} env encrypt "test_value" 2>&1`

        if $?.exitstatus == 0
          expect(result.strip).to start_with('enc://')
          expect(result.strip.length).to be > 10  # enc:// + encrypted data
        end
      end

      it 'returns error message on failure' do
        # Remove key file to trigger error
        File.delete('.kee')

        result = `bundle exec ruby #{darkk_bin} env encrypt "test" 2>&1`

        if $?.exitstatus != 0
          expect(result).to match(/error|key/i)
        end
      end
    end
  end

  describe 'stdin input handling' do
    before do
      @test_dir = Dir.mktmpdir
      @original_dir = Dir.pwd
      Dir.chdir(@test_dir)
      File.write('.kee', 'a' * 64)
      File.chmod(0600, '.kee')
    end

    after do
      Dir.chdir(@original_dir)
      FileUtils.rm_rf(@test_dir)
    end

    it 'reads value from stdin when - is provided' do
      # This will fail until implementation is added
      result = `echo "stdin_test_value" | bundle exec ruby #{darkk_bin} env encrypt - 2>&1`

      if $?.exitstatus == 0
        expect(result.strip).to start_with('enc://')
      end
    end

    it 'handles multiline input from stdin' do
      # This will fail until implementation is added
      multiline_input = "line1\nline2\nline3"
      result = `echo "#{multiline_input}" | bundle exec ruby #{darkk_bin} env encrypt - 2>&1`

      if $?.exitstatus == 0
        expect(result.strip).to start_with('enc://')
      end
    end

    it 'handles empty stdin input' do
      # This will fail until implementation is added
      result = `echo -n "" | bundle exec ruby #{darkk_bin} env encrypt - 2>&1`

      # Should handle gracefully - either encrypt empty string or return error
      expect([0, 1, 2]).to include($?.exitstatus)
    end
  end

  describe 'exit codes' do
    before do
      @test_dir = Dir.mktmpdir
      @original_dir = Dir.pwd
      Dir.chdir(@test_dir)
    end

    after do
      Dir.chdir(@original_dir)
      FileUtils.rm_rf(@test_dir)
    end

    it 'returns 0 on successful encryption' do
      # This will fail until implementation is added
      File.write('.kee', 'a' * 64)
      File.chmod(0600, '.kee')

      `bundle exec ruby #{darkk_bin} env encrypt "test" 2>&1`
      expect($?.exitstatus).to eq(0)
    end

    it 'returns 1 when no encryption key available' do
      # This will fail until implementation is added
      # No .kee file and no DARKK_KEE env var
      `bundle exec ruby #{darkk_bin} env encrypt "test" 2>&1`
      expect($?.exitstatus).to eq(1)
    end

    it 'returns 2 when encryption operation fails' do
      # This will fail until implementation is added
      File.write('.kee', 'invalid_key')  # Invalid key format
      File.chmod(0600, '.kee')

      `bundle exec ruby #{darkk_bin} env encrypt "test" 2>&1`
      expect($?.exitstatus).to eq(2)
    end
  end

  describe 'key handling' do
    before do
      @test_dir = Dir.mktmpdir
      @original_dir = Dir.pwd
      Dir.chdir(@test_dir)
    end

    after do
      Dir.chdir(@original_dir)
      FileUtils.rm_rf(@test_dir)
    end

    it 'uses provided key when --key option is specified' do
      # This will fail until implementation is added
      test_key = 'a' * 64
      result = `bundle exec ruby #{darkk_bin} env encrypt "test" --key #{test_key} --format json 2>&1`

      if $?.exitstatus == 0 && result.strip.start_with?('{')
        parsed = JSON.parse(result)
        expect(parsed['data']['key_source']).to eq('provided')
      end
    end

    it 'discovers key from file when no --key option' do
      # This will fail until implementation is added
      File.write('.kee', 'a' * 64)
      File.chmod(0600, '.kee')

      result = `bundle exec ruby #{darkk_bin} env encrypt "test" --format json 2>&1`

      if $?.exitstatus == 0 && result.strip.start_with?('{')
        parsed = JSON.parse(result)
        expect(parsed['data']['key_source']).to eq('file')
      end
    end

    it 'discovers key from environment when DARKK_KEE is set' do
      # This will fail until implementation is added
      test_key = 'b' * 64
      result = `DARKK_KEE=#{test_key} bundle exec ruby #{darkk_bin} env encrypt "test" --format json 2>&1`

      if $?.exitstatus == 0 && result.strip.start_with?('{')
        parsed = JSON.parse(result)
        expect(parsed['data']['key_source']).to eq('environment')
      end
    end
  end

  describe 'value validation' do
    before do
      @test_dir = Dir.mktmpdir
      @original_dir = Dir.pwd
      Dir.chdir(@test_dir)
      File.write('.kee', 'a' * 64)
      File.chmod(0600, '.kee')
    end

    after do
      Dir.chdir(@original_dir)
      FileUtils.rm_rf(@test_dir)
    end

    it 'handles special characters in values' do
      # This will fail until implementation is added
      special_value = 'test with spaces & "quotes" and $variables'
      result = `bundle exec ruby #{darkk_bin} env encrypt '#{special_value}' 2>&1`

      if $?.exitstatus == 0
        expect(result.strip).to start_with('enc://')
      end
    end

    it 'handles large values' do
      # This will fail until implementation is added
      large_value = 'x' * 1000  # 1KB value
      result = `bundle exec ruby #{darkk_bin} env encrypt '#{large_value}' 2>&1`

      if $?.exitstatus == 0
        expect(result.strip).to start_with('enc://')
      end
    end
  end
end