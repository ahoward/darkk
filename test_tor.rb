#!/usr/bin/env ruby

require 'net/http'
require 'socksify/http'
require 'uri'

# Test with Tor Project site
url = 'http://2gzyxa5ihm7nsggfxnu52rck2vv4rvmdlkiu3zzui5du4xyclen53wid.onion/index.html'
uri = URI(url)

puts "Testing connection to: #{url}"
puts "Using SOCKS proxy: 127.0.0.1:9050"

begin
  # This should use SOCKS5 with hostname resolution
  Net::HTTP.SOCKSProxy('127.0.0.1', 9050).start(uri.host, uri.port,
    use_ssl: false,
    open_timeout: 30,
    read_timeout: 30) do |http|
    
    request = Net::HTTP::Get.new(uri.request_uri)
    response = http.request(request)
    
    puts "Success! Status: #{response.code}"
    puts "Body size: #{response.body.length} bytes"
    puts "Title: #{response.body[/<title>(.*?)<\/title>/mi, 1]}"
  end
rescue => e
  puts "Error: #{e.message}"
  puts "Backtrace: #{e.backtrace.first(3).join("\n")}"
end