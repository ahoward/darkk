#!/usr/bin/env ruby

# Darkk End-to-End Test Script
# Tests all major functionality of the darkk scraper

require_relative 'lib/darkk'
require 'tempfile'
require 'fileutils'

class DarkkTester
  def initialize
    @test_db = "/tmp/test_darkk.db"
    @test_config = "/tmp/test_darkk_config.yml"
    @failed_tests = []
    @passed_tests = []
    
    setup_test_environment
  end
  
  def run_all_tests
    puts "🧪 Starting Darkk End-to-End Tests"
    puts "=" * 50
    
    test_configuration
    test_storage_operations  
    test_tor_integration
    test_scraping_functionality
    test_cli_commands
    test_demo_mode
    
    print_results
    cleanup
  end
  
  private
  
  def setup_test_environment
    # Create test configuration
    config_content = <<~YAML
      tor:
        host: 127.0.0.1
        port: 9050
        timeout: 30
      storage:
        database_path: #{@test_db}
        content_path: /tmp/test_darkk_content
        compress_content: false
      scraping:
        concurrent_connections: 2
        retry_attempts: 2
        delay_between_requests: 1
        timeout: 30
      logging:
        level: info
        file: /tmp/test_darkk.log
    YAML
    
    File.write(@test_config, config_content)
    
    # Clean up any existing test database
    File.delete(@test_db) if File.exist?(@test_db)
  end
  
  def test_configuration
    test_name = "Configuration Loading"
    begin
      config = Darkk::Configuration.load(@test_config)
      assert config.dig('tor', 'host') == '127.0.0.1'
      assert config.dig('storage', 'database_path') == @test_db
      pass_test(test_name)
    rescue => e
      fail_test(test_name, e.message)
    end
  end
  
  def test_storage_operations
    test_name = "Storage Operations"
    begin
      storage = Darkk::Storage.new(@test_db)
      
      # Test saving content
      content = Darkk::ScrapedContent.new(
        url: 'https://test.example.com',
        content_hash: 'test123',
        status: 'success',
        status_code: 200,
        scraped_at: Time.now
      )
      
      result = storage.save_content(content)
      assert result == true
      
      # Test retrieving content
      retrieved = storage.find_by_url('https://test.example.com')
      assert retrieved != nil
      assert retrieved.url == 'https://test.example.com'
      
      storage.close
      pass_test(test_name)
    rescue => e
      fail_test(test_name, e.message)
    end
  end
  
  def test_tor_integration
    test_name = "Tor Integration"
    begin
      if Darkk::Configuration.tor_accessible?
        # Test TorClient
        client = Darkk::TorClient.new
        # Don't actually make a request, just test initialization
        assert client.respond_to?(:fetch)
        pass_test(test_name)
      else
        skip_test(test_name, "Tor not accessible")
      end
    rescue => e
      fail_test(test_name, e.message)
    end
  end
  
  def test_scraping_functionality
    test_name = "Scraping Functionality"
    begin
      # Test with httpbin (publicly accessible test API)
      scraper = Darkk::Scraper.new
      result = scraper.scrape('https://httpbin.org/html')
      
      assert result.success?
      assert result.status_code == 200
      assert result.content_size > 0
      # Note: title might be empty for some test URLs
      
      pass_test(test_name)
    rescue => e
      fail_test(test_name, e.message)
    end
  end
  
  def test_cli_commands
    test_name = "CLI Commands"
    begin
      # Test help command
      output = `ruby -Ilib bin/darkk help`
      assert $?.success?
      assert output.include?('Usage:')
      
      # Test config command  
      output = `ruby -Ilib bin/darkk config`
      assert $?.success?
      assert output.include?('Configuration Status')
      
      pass_test(test_name)
    rescue => e
      fail_test(test_name, e.message)
    end
  end
  
  def test_demo_mode
    test_name = "Demo Mode"
    begin
      # Test that demo mode initializes without errors
      config = Darkk::Configuration.load
      scraper = Darkk::DemoScraper.new(config)
      assert scraper.respond_to?(:scrape)
      
      pass_test(test_name)
    rescue => e
      fail_test(test_name, e.message)
    end
  end
  
  def assert(condition)
    raise "Assertion failed" unless condition
  end
  
  def pass_test(name)
    @passed_tests << name
    puts "✅ #{name}"
  end
  
  def fail_test(name, error)
    @failed_tests << { name: name, error: error }
    puts "❌ #{name}: #{error}"
  end
  
  def skip_test(name, reason)
    puts "⏭️  #{name}: #{reason}"
  end
  
  def print_results
    puts
    puts "=" * 50
    puts "🎯 Test Results"
    puts "Passed: #{@passed_tests.length}"
    puts "Failed: #{@failed_tests.length}"
    puts
    
    if @failed_tests.any?
      puts "❌ Failed Tests:"
      @failed_tests.each do |test|
        puts "  - #{test[:name]}: #{test[:error]}"
      end
      puts
    end
    
    if @failed_tests.empty?
      puts "🎉 All tests passed! Darkk is working correctly."
    else
      puts "⚠️  Some tests failed. Please check the errors above."
    end
  end
  
  def cleanup
    File.delete(@test_db) if File.exist?(@test_db)
    File.delete(@test_config) if File.exist?(@test_config)
    FileUtils.rm_rf("/tmp/test_darkk_content") if Dir.exist?("/tmp/test_darkk_content")
    File.delete("/tmp/test_darkk.log") if File.exist?("/tmp/test_darkk.log")
  end
end

# Run tests if this file is executed directly
if __FILE__ == $0
  DarkkTester.new.run_all_tests
end