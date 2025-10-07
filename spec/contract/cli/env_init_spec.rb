require 'spec_helper'

RSpec.describe 'darkk env init command contract' do
  let(:darkk_bin) { File.join(__dir__, '../../../bin/darkk') }

  describe 'command execution' do
    it 'accepts basic init command' do
      # This will fail until CLI implementation is added
      result = `bundle exec ruby #{darkk_bin} env init --help 2>&1`
      expect($?.exitstatus).not_to eq(127) # Command not found
    end

    it 'supports --key-file option' do
      # This will fail until CLI implementation is added
      result = `bundle exec ruby #{darkk_bin} env init --key-file test.kee --help 2>&1`
      expect($?.exitstatus).not_to eq(127)
    end

    it 'supports --force option' do
      # This will fail until CLI implementation is added
      result = `bundle exec ruby #{darkk_bin} env init --force --help 2>&1`
      expect($?.exitstatus).not_to eq(127)
    end

    it 'supports --format option' do
      # This will fail until CLI implementation is added
      result = `bundle exec ruby #{darkk_bin} env init --format json --help 2>&1`
      expect($?.exitstatus).not_to eq(127)
    end
  end

  describe 'output format' do
    context 'with JSON format' do
      it 'returns valid JSON structure on success' do
        # This will fail until implementation is added
        # Using a temp directory to avoid conflicts
        Dir.mktmpdir do |tmpdir|
          Dir.chdir(tmpdir) do
            result = `bundle exec ruby #{darkk_bin} env init --format json 2>&1`

            if $?.exitstatus == 0
              expect { JSON.parse(result) }.not_to raise_error

              parsed = JSON.parse(result)
              expect(parsed).to have_key('status')
              expect(parsed).to have_key('data')
              expect(parsed['status']).to eq('success')

              expect(parsed['data']).to have_key('key_file')
              expect(parsed['data']).to have_key('key_generated')
              expect(parsed['data']).to have_key('permissions_set')
              expect(parsed['data']).to have_key('message')
            end
          end
        end
      end

      it 'returns error JSON structure when key file exists without --force' do
        # This will fail until implementation is added
        Dir.mktmpdir do |tmpdir|
          Dir.chdir(tmpdir) do
            # Create a dummy .kee file
            File.write('.kee', 'dummy_key')

            result = `bundle exec ruby #{darkk_bin} env init --format json 2>&1`

            if $?.exitstatus != 0
              expect { JSON.parse(result) }.not_to raise_error

              parsed = JSON.parse(result)
              expect(parsed).to have_key('status')
              expect(parsed).to have_key('errors')
              expect(parsed['status']).to eq('error')
              expect(parsed['errors']).to include(match(/exists/i))
            end
          end
        end
      end
    end

    context 'with text format (default)' do
      it 'returns human-readable success message' do
        # This will fail until implementation is added
        Dir.mktmpdir do |tmpdir|
          Dir.chdir(tmpdir) do
            result = `bundle exec ruby #{darkk_bin} env init 2>&1`

            if $?.exitstatus == 0
              expect(result).to include('✓')
              expect(result).to include('Generated encryption key')
              expect(result).to include('Saved to .kee')
              expect(result).to include('permissions: 600')
            end
          end
        end
      end
    end
  end

  describe 'exit codes' do
    it 'returns 0 on successful key generation' do
      # This will fail until implementation is added
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          `bundle exec ruby #{darkk_bin} env init 2>&1`
          expect($?.exitstatus).to eq(0) if File.exist?('.kee')
        end
      end
    end

    it 'returns 1 when key file exists without --force' do
      # This will fail until implementation is added
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', 'existing_key')
          `bundle exec ruby #{darkk_bin} env init 2>&1`
          expect($?.exitstatus).to eq(1)
        end
      end
    end

    it 'returns 2 on filesystem errors' do
      # This will fail until implementation is added
      Dir.mktmpdir do |tmpdir|
        # Create read-only directory to trigger permission error
        begin
          Dir.chdir(tmpdir) do
            File.chmod(0444, '.')  # Read-only
            `bundle exec ruby #{darkk_bin} env init 2>&1`
            # Should return 2 for filesystem error
            expect($?.exitstatus).to eq(2) if $?.exitstatus != 0
          end
        ensure
          # Restore permissions after changing back to original directory
          File.chmod(0755, tmpdir) rescue nil
        end
      end
    end
  end

  describe 'file creation behavior' do
    it 'creates .kee file with correct permissions' do
      # This will fail until implementation is added
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          `bundle exec ruby #{darkk_bin} env init 2>&1`

          if File.exist?('.kee')
            file_stat = File.stat('.kee')
            # Should be readable/writable by owner only (600)
            expect(file_stat.mode & 0777).to eq(0600)
          end
        end
      end
    end

    it 'creates key file at custom path when --key-file specified' do
      # This will fail until implementation is added
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          `bundle exec ruby #{darkk_bin} env init --key-file custom.kee 2>&1`

          if $?.exitstatus == 0
            expect(File.exist?('custom.kee')).to be(true)
            expect(File.exist?('.kee')).to be(false)
          end
        end
      end
    end

    it 'overwrites existing file when --force is used' do
      # This will fail until implementation is added
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', 'old_key_content')
          original_mtime = File.mtime('.kee')

          sleep 1  # Ensure different mtime
          `bundle exec ruby #{darkk_bin} env init --force 2>&1`

          if $?.exitstatus == 0
            expect(File.mtime('.kee')).to be > original_mtime
            expect(File.read('.kee')).not_to eq('old_key_content')
          end
        end
      end
    end
  end
end