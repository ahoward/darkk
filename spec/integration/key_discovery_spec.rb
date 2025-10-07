require 'spec_helper'
require_relative '../../lib/darkk/env_encryption'
require 'tmpdir'
require 'fileutils'

RSpec.describe 'Key Discovery Integration' do
  describe 'hierarchical key discovery' do
    it 'finds key from DARKK_KEE environment variable first' do
      original_env = ENV['DARKK_KEE']
      test_key = 'a' * 64  # 64 character hex key

      begin
        ENV['DARKK_KEE'] = test_key

        result = Darkk::EnvEncryption.find_encryption_key

        expect(result[:status]).to eq('success')
        expect(result[:data][:key_present]).to be(true)
        expect(result[:data][:key_source]).to eq('environment')
        expect(result[:data][:file_path]).to be_nil
      ensure
        ENV['DARKK_KEE'] = original_env
      end
    end

    it 'searches directory hierarchy for .kee files when no env var' do
      original_env = ENV['DARKK_KEE']
      ENV['DARKK_KEE'] = nil

      Dir.mktmpdir do |tmpdir|
        # Create nested directory structure
        parent_dir = tmpdir
        child_dir = File.join(tmpdir, 'child')
        grandchild_dir = File.join(child_dir, 'grandchild')

        FileUtils.mkdir_p(grandchild_dir)

        # Place key in parent directory
        key_file = File.join(parent_dir, '.kee')
        test_key = 'b' * 64
        File.write(key_file, test_key)
        File.chmod(0600, key_file)

        # Change to grandchild directory and search
        Dir.chdir(grandchild_dir) do
          result = Darkk::EnvEncryption.find_encryption_key

          expect(result[:status]).to eq('success')
          expect(result[:data][:key_present]).to be(true)
          expect(result[:data][:key_source]).to eq('file')
          expect(result[:data][:file_path]).to eq(key_file)
        end
      end

      ENV['DARKK_KEE'] = original_env
    end

    it 'finds key in current directory first before searching parents' do
      original_env = ENV['DARKK_KEE']
      ENV['DARKK_KEE'] = nil

      Dir.mktmpdir do |tmpdir|
        parent_dir = tmpdir
        child_dir = File.join(tmpdir, 'child')
        FileUtils.mkdir_p(child_dir)

        # Place different keys in parent and child
        parent_key_file = File.join(parent_dir, '.kee')
        child_key_file = File.join(child_dir, '.kee')

        File.write(parent_key_file, 'a' * 64)
        File.write(child_key_file, 'b' * 64)
        File.chmod(0600, parent_key_file)
        File.chmod(0600, child_key_file)

        # Search from child directory
        Dir.chdir(child_dir) do
          result = Darkk::EnvEncryption.find_encryption_key

          expect(result[:status]).to eq('success')
          expect(result[:data][:key_source]).to eq('file')
          expect(result[:data][:file_path]).to eq(child_key_file)
        end
      end

      ENV['DARKK_KEE'] = original_env
    end

    it 'returns error when no key found anywhere' do
      original_env = ENV['DARKK_KEE']
      ENV['DARKK_KEE'] = nil

      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          result = Darkk::EnvEncryption.find_encryption_key

          expect(result[:status]).to eq('error')
          expect(result[:data][:key_present]).to be(false)
          expect(result[:data][:key_source]).to be_nil
          expect(result[:errors]).not_to be_empty
          expect(result[:errors].first).to match(/key.*not.*found/i)
        end
      end

      ENV['DARKK_KEE'] = original_env
    end

    it 'handles permission errors gracefully' do
      original_env = ENV['DARKK_KEE']
      ENV['DARKK_KEE'] = nil

      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          key_file = File.join(tmpdir, '.kee')
          File.write(key_file, 'test_key')
          File.chmod(0000, key_file)  # No permissions

          result = Darkk::EnvEncryption.find_encryption_key

          # Should not crash, should return error status
          expect(result[:status]).to eq('error')
          expect(result[:data][:key_present]).to be(false)

          # Restore permissions for cleanup
          File.chmod(0600, key_file)
        end
      end

      ENV['DARKK_KEE'] = original_env
    end
  end

  describe 'key validation' do
    it 'validates key format from environment variable' do
      original_env = ENV['DARKK_KEE']

      begin
        # Test invalid key format
        ENV['DARKK_KEE'] = 'invalid_key'

        result = Darkk::EnvEncryption.find_encryption_key

        expect(result[:status]).to eq('error')
        expect(result[:errors]).to include(match(/invalid.*key.*format/i))
      ensure
        ENV['DARKK_KEE'] = original_env
      end
    end

    it 'validates key format from file' do
      original_env = ENV['DARKK_KEE']
      ENV['DARKK_KEE'] = nil

      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          key_file = File.join(tmpdir, '.kee')
          File.write(key_file, 'invalid_key_format')
          File.chmod(0600, key_file)

          result = Darkk::EnvEncryption.find_encryption_key

          expect(result[:status]).to eq('error')
          expect(result[:errors]).to include(match(/invalid.*key.*format/i))
        end
      end

      ENV['DARKK_KEE'] = original_env
    end
  end
end