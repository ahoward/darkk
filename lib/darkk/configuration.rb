require 'yaml'
require 'fileutils'

module Darkk
  class Configuration
    DEFAULT_CONFIG = {
      'tor' => {
        'host' => '127.0.0.1',
        'port' => 9050,
        'timeout' => 30
      },
      'scraping' => {
        'concurrent_connections' => 5,
        'retry_attempts' => 3,
        'delay_between_requests' => 2,
        'timeout' => 30
      },
      'storage' => {
        'database_path' => '~/.darkk/darkk.db',
        'content_path' => '~/.darkk/content',
        'compress_content' => true
      },
      'logging' => {
        'level' => 'info',
        'file' => '~/.darkk/darkk.log'
      }
    }.freeze

    def self.load(config_path = nil)
      config_path ||= default_config_path
      
      if File.exist?(config_path)
        loaded_config = YAML.load_file(config_path)
        merge_configs(DEFAULT_CONFIG, loaded_config)
      else
        DEFAULT_CONFIG
      end
    rescue => e
      puts "Warning: Error loading config from #{config_path}: #{e.message}"
      puts "Using default configuration"
      DEFAULT_CONFIG
    end
    
    def self.config_info
      config = load
      
      {
        'config_file' => config_file_status,
        'database_path' => expand_path(config.dig('storage', 'database_path')),
        'content_path' => expand_path(config.dig('storage', 'content_path')),
        'log_file' => expand_path(config.dig('logging', 'file')),
        'tor_proxy' => "#{config.dig('tor', 'host')}:#{config.dig('tor', 'port')}",
        'concurrent_connections' => config.dig('scraping', 'concurrent_connections'),
        'retry_attempts' => config.dig('scraping', 'retry_attempts'),
        'request_timeout' => config.dig('scraping', 'timeout'),
        'delay_between_requests' => config.dig('scraping', 'delay_between_requests'),
        'compress_content' => config.dig('storage', 'compress_content'),
        'log_level' => config.dig('logging', 'level')
      }
    end
    
    def self.database_exists?
      config = load
      db_path = expand_path(config.dig('storage', 'database_path'))
      File.exist?(db_path)
    end
    
    def self.tor_accessible?
      require 'socket'
      config = load
      host = config.dig('tor', 'host')
      port = config.dig('tor', 'port')
      
      begin
        socket = TCPSocket.new(host, port)
        socket.close
        true
      rescue
        false
      end
    end
    
    def self.storage_directory_exists?
      config = load
      content_path = expand_path(config.dig('storage', 'content_path'))
      Dir.exist?(content_path)
    end
    
    private
    
    def self.default_config_path
      [
        'config/darkk.yml',
        '~/.darkk/config.yml',
        '/etc/darkk/config.yml'
      ].map { |path| expand_path(path) }
       .find { |path| File.exist?(path) } || '~/.darkk/config.yml'
    end
    
    def self.config_file_status
      config_path = default_config_path
      expanded_path = expand_path(config_path)
      
      if File.exist?(expanded_path)
        {
          'path' => expanded_path,
          'exists' => true,
          'readable' => File.readable?(expanded_path),
          'size' => File.size(expanded_path)
        }
      else
        {
          'path' => expanded_path,
          'exists' => false,
          'using_defaults' => true
        }
      end
    end
    
    def self.expand_path(path)
      return nil unless path
      File.expand_path(path)
    end
    
    def self.merge_configs(default, loaded)
      result = default.dup
      loaded.each do |key, value|
        if result[key].is_a?(Hash) && value.is_a?(Hash)
          result[key] = merge_configs(result[key], value)
        else
          result[key] = value
        end
      end
      result
    end
  end
end