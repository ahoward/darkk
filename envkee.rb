#! /usr/bin/env ruby

require 'dotenv'
require 'openssl'
require 'securerandom'

module EnvKee
end

module EnvKee
  class Error < ::StandardError
  end

  class Key < ::String
    attr_reader :file

    def initialize(string, file: nil)
      super(string)
      @file = file.to_s
    end
  end

  def find_key!
    if ENV['KEE']
      @key = Key.new(ENV['KEE'])
    else
      dir = Dir.pwd

      while dir != '/'
        file = File.join(dir, '.kee')

        if File.exist?(file)
          key = File.read(file).strip
          @key = Key.new(key, file:)
          return @key
        end

        dir = File.dirname(dir)
      end

      raise Error.new("key not found in ENV or .kee file!?")
    end
  end

  def load
    find_key!

    loaded = Dotenv.load

    loaded.each do |key, value|
      if value =~ %r{^enc://}
        encrypted = value.split('//', 2).last
        decrypted = decrypt(encrypted)
        env[key] = decrypted
        ENV[key] = decrypted
      end
    end
  end

  def env
    @env ||= {}
  end

  def key
    find_key! rescue nil
  end

  def key!
    find_key!
  end

  def generate_key(length: 32)
    SecureRandom.hex(length)
  end

  def encrypt(string, key: EnvKee.key)
    cipher = OpenSSL::Cipher.new('aes-256-cbc')
    cipher.encrypt
    cipher.key = [key].pack('H*')
    encrypted = cipher.update(string) + cipher.final
    "enc://#{encrypted.unpack1('H*')}"
  end

  def decrypt(string, key: EnvKee.key)
    string = string.to_s.split('enc://').last
    encrypted = [string].pack('H*')
    cipher = OpenSSL::Cipher.new('aes-256-cbc')
    cipher.decrypt
    cipher.key = [key].pack('H*')
    cipher.update(encrypted) + cipher.final
  end

  module CLI
    TLDR = <<~____
      NAME
        envkee

      TL;DR;
        ~> envkee help
        ~> envkee show
        ~> envkee encrypt $value
        ~> envkee decrypt $value
    ____

    MODES = %w[
      help
      init
      show
      encrypt
      decrypt
    ]

    def run!
      setup!

      run_mode!
    end

    def run_mode!
      abort "no such mode=#{ @mode }" unless MODES.include?(@mode.to_s)

      begin
        send "run_#{ @mode }!"
      rescue EnvKee::Error => e
        abort(e.message)
      end
    end

    def run_help!
      abort TLDR
    end

    def run_init!
      key = EnvKee.generate_key

      dir = Dir.pwd

      Dir.chdir(dir) do
        file = '.kee'
        IO.binwrite(file, key)
        run_show!
      end
    end

    def run_show!
      show = {
        key: {
          value: EnvKee.key,
          file: EnvKee.key.file
        },
        env: EnvKee.env,
      }

      puts JSON.pretty_generate(show)
    end

    def run_encrypt!
      value = get_value!(prompt: :encrypt)

      encrypted = EnvKee.encrypt(value)

      puts encrypted
    end

    def run_decrypt!
      value = get_value!(prompt: :decrypt)

      decrypted = EnvKee.decrypt(value)

      puts decrypted
    end

    def get_value!(prompt: 'value')
      arg = ARGV.shift

      value =
        if arg
          arg == '-' ? $stdin.read : arg
        else
          if $stdin.tty?
            readline("#{ prompt }:")
          else
            $stdin.read
          end
        end

      abort 'no value' unless value

      value.strip
    end

    def readline(prompt = nil, prefix: '[ENVKEE]')
      prompt = [prefix, prompt, ' '].compact.join(' ').strip + ' '
      Readline.readline(prompt)
    end

    def setup!
      @mode = ARGV.shift || 'help'
    end

    extend self
  end

  extend self
end

require 'json'
require 'readline'
require 'fileutils'

if $0 == __FILE__
  EnvKee::CLI.run!
end
