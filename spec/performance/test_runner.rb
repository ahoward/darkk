#!/usr/bin/env ruby
require 'rspec'
require 'bundler/setup'

# Load only the necessary components
require_relative '../../lib/darkk/content_processor'

# Create a minimal test environment
RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end
end

# Load the performance test
load File.expand_path('../test_streaming.rb', __FILE__)