#!/usr/bin/env ruby

require_relative 'lib/darkk'

storage = Darkk::Storage.new

# Add some test scraped content
test_urls = [
  {
    url: 'http://example.onion',
    status: 'success',
    status_code: 200,
    content_size: 2048,
    title: 'Example Onion Site',
    content_hash: 'a1b2c3d4e5f6'
  },
  {
    url: 'http://test.onion',
    status: 'failed',
    status_code: nil,
    content_size: 0,
    title: nil,
    error_message: 'Connection timeout',
    content_hash: 'failed001'
  },
  {
    url: 'http://demo.onion',
    status: 'success',
    status_code: 200,
    content_size: 5120,
    title: 'Demo Site - Dark Web Testing',
    content_hash: 'demo12345'
  },
  {
    url: 'http://timeout.onion',
    status: 'timeout',
    status_code: nil,
    content_size: 0,
    error_message: 'Request timed out after 30 seconds',
    content_hash: 'timeout01'
  }
]

puts "Adding test scraped content..."

test_urls.each_with_index do |data, index|
  content = Darkk::ScrapedContent.new(data)
  content.scraped_at = Time.now - (index * 3600) # Spread out over hours
  
  if storage.save_content(content)
    puts "✓ Added: #{content.url} (#{content.status})"
  else
    puts "✗ Failed to add: #{content.url}"
  end
end

storage.close
puts "\n✅ Test data added! Run 'darkk list' to see results."