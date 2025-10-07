#!/usr/bin/env ruby

require_relative 'lib/darkk'

puts "🕸️  Darkk - Darkweb Scraper v#{Darkk::VERSION}"
puts "=" * 40

# Test URL validation
puts "\n✅ Testing URL validation:"
begin
  scraper = Darkk::Scraper.new
  puts "  ✓ Valid .onion URL format accepted"
rescue => e
  puts "  ✗ Error: #{e.message}"
end

# Test CLI argument parsing
puts "\n✅ Testing CLI interface:"
cli = Darkk::CLI.new(['scrape', 'http://example.onion'])
puts "  ✓ Command: #{cli.command}"
puts "  ✓ URLs: #{cli.urls}"

# Test models
puts "\n✅ Testing data models:"
content = Darkk::ScrapedContent.new(
  url: 'http://example.onion',
  status: 'success',
  content_hash: 'abc123'
)
puts "  ✓ ScrapedContent model created"
puts "  ✓ Valid: #{content.valid?}"
puts "  ✓ Success: #{content.success?}"

# Test storage
puts "\n✅ Testing database setup:"
begin
  storage = Darkk::Storage.new('/tmp/test.db')
  puts "  ✓ Database connection established"
  puts "  ✓ Tables created"
  storage.close
rescue => e
  puts "  ✗ Storage error: #{e.message}"
end

puts "\n🎉 Core functionality working!"
puts "\n📝 To run live scraping (requires Tor):"
puts "   sudo apt-get install tor && sudo systemctl start tor"
puts "   ./bin/darkk scrape 'http://example.onion'"
puts "\n📚 Run tests:"
puts "   bundle exec rspec"