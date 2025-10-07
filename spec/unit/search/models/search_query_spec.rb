require 'spec_helper'
require 'darkk/search/models/search_query'

RSpec.describe Darkk::Search::Models::SearchQuery do
  describe '#initialize' do
    context 'with valid parameters' do
      it 'creates a SearchQuery with default values' do
        query = described_class.new(query: 'bitcoin wallet')

        expect(query.query).to eq('bitcoin wallet')
        expect(query.limit).to eq(20)
        expect(query.provider).to eq('auto')
        expect(query.format).to eq('text')
        expect(query.timeout).to eq(30)
      end

      it 'creates a SearchQuery with custom values' do
        query = described_class.new(
          query: 'marketplace',
          limit: 10,
          provider: 'ahmia',
          format: 'json',
          timeout: 60
        )

        expect(query.query).to eq('marketplace')
        expect(query.limit).to eq(10)
        expect(query.provider).to eq('ahmia')
        expect(query.format).to eq('json')
        expect(query.timeout).to eq(60)
      end

      it 'handles string numbers for numeric fields' do
        query = described_class.new(query: 'test', limit: '15', timeout: '45')

        expect(query.limit).to eq(15)
        expect(query.timeout).to eq(45)
      end

      it 'normalizes provider and format to lowercase' do
        query = described_class.new(
          query: 'test',
          provider: 'AHMIA',
          format: 'JSON'
        )

        expect(query.provider).to eq('ahmia')
        expect(query.format).to eq('json')
      end
    end

    context 'with invalid parameters' do
      it 'raises error for empty query' do
        expect {
          described_class.new(query: '')
        }.to raise_error(ArgumentError, /Query parameter is required/)
      end

      it 'raises error for nil query' do
        expect {
          described_class.new(query: nil)
        }.to raise_error(ArgumentError, /Query parameter is required/)
      end

      it 'raises error for whitespace-only query' do
        expect {
          described_class.new(query: '   ')
        }.to raise_error(ArgumentError, /Query parameter is required/)
      end

      it 'raises error for query too long' do
        long_query = 'a' * 501
        expect {
          described_class.new(query: long_query)
        }.to raise_error(ArgumentError, /Query must be no more than 500 characters/)
      end

      it 'raises error for limit too low' do
        expect {
          described_class.new(query: 'test', limit: 0)
        }.to raise_error(ArgumentError, /Limit must be between 1 and 100/)
      end

      it 'raises error for limit too high' do
        expect {
          described_class.new(query: 'test', limit: 101)
        }.to raise_error(ArgumentError, /Limit must be between 1 and 100/)
      end

      it 'raises error for invalid provider' do
        expect {
          described_class.new(query: 'test', provider: 'invalid')
        }.to raise_error(ArgumentError, /Provider must be one of: ahmia, duckduckgo, auto/)
      end

      it 'raises error for invalid format' do
        expect {
          described_class.new(query: 'test', format: 'xml')
        }.to raise_error(ArgumentError, /Format must be one of: text, json, csv/)
      end

      it 'raises error for timeout too low' do
        expect {
          described_class.new(query: 'test', timeout: 0)
        }.to raise_error(ArgumentError, /Timeout must be between 1 and 120/)
      end

      it 'raises error for timeout too high' do
        expect {
          described_class.new(query: 'test', timeout: 121)
        }.to raise_error(ArgumentError, /Timeout must be between 1 and 120/)
      end
    end
  end

  describe '#valid?' do
    it 'returns true for valid query' do
      query = described_class.new(query: 'valid query')
      expect(query.valid?).to be true
    end

    it 'returns false for invalid parameters without raising' do
      # Create a valid query first
      query = described_class.new(query: 'test')

      # Mock validation to fail
      allow(query).to receive(:validate!).and_raise(ArgumentError)

      expect(query.valid?).to be false
    end
  end

  describe '#to_h' do
    it 'returns hash representation' do
      query = described_class.new(
        query: 'test query',
        limit: 15,
        provider: 'ahmia',
        format: 'json',
        timeout: 45
      )

      expected_hash = {
        query: 'test query',
        limit: 15,
        provider: 'ahmia',
        format: 'json',
        timeout: 45
      }

      expect(query.to_h).to eq(expected_hash)
    end
  end

  describe '#sanitized_query' do
    it 'returns empty string for nil query' do
      query = described_class.new(query: 'temp')
      query.instance_variable_set(:@query, nil)
      expect(query.sanitized_query).to eq('')
    end

    it 'returns empty string for empty query' do
      query = described_class.new(query: 'temp')
      query.instance_variable_set(:@query, '')
      expect(query.sanitized_query).to eq('')
    end

    it 'removes HTML tags' do
      query = described_class.new(query: 'test <script>alert(1)</script> query')
      expect(query.sanitized_query).to eq('test+alert%281%29+query')
    end

    it 'removes dangerous characters' do
      query = described_class.new(query: 'test&"\'<>query')
      expect(query.sanitized_query).to eq('testquery')
    end

    it 'URL encodes the result' do
      query = described_class.new(query: 'bitcoin marketplace')
      expect(query.sanitized_query).to eq('bitcoin+marketplace')
    end

    it 'strips whitespace' do
      query = described_class.new(query: '  test query  ')
      expect(query.sanitized_query).to eq('test+query')
    end
  end
end