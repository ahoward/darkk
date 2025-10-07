#!/usr/bin/env ruby

require_relative 'lib/darkk'

config = Darkk::Configuration.load
db_path = File.expand_path(config.dig('storage', 'database_path'))
content_path = File.expand_path(config.dig('storage', 'content_path'))

require 'fileutils'
FileUtils.mkdir_p(File.dirname(db_path))
FileUtils.mkdir_p(content_path)

puts "✓ Created database directory: #{File.dirname(db_path)}"
puts "✓ Created content directory: #{content_path}"