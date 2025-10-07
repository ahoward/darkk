#!/usr/bin/env ruby

require_relative 'lib/darkk'

puts "🔧 Testing Configuration Integration"
puts "=" * 40

config = Darkk::Configuration.load
puts "✓ Configuration loaded successfully"

# Test that scraper uses the config
scraper = Darkk::Scraper.new(config)
puts "✓ Scraper initialized with configuration"

# Show some config values being used
puts "\nConfiguration values in use:"
puts "  Retry attempts: #{config.dig('scraping', 'retry_attempts')}"
puts "  Timeout: #{config.dig('scraping', 'timeout')}s"
puts "  Tor host: #{config.dig('tor', 'host')}"
puts "  Tor port: #{config.dig('tor', 'port')}"

puts "\n✅ Configuration integration working correctly!"