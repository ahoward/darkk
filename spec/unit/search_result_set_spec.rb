require 'spec_helper'
require_relative '../../lib/darkk/search/models/search_result_set'

RSpec.describe Darkk::Search::Models::SearchResultSet do
  let(:sample_query) do
    {
      query: 'bitcoin',
      limit: 10,
      provider: 'ahmia',
      format: 'json',
      timeout: 30
    }
  end

  let(:sample_results) do
    [
      {
        url: 'http://3g2upl4pq6kufc4m.onion',
        title: 'DuckDuckGo',
        description: 'Search engine',
        provider: 'ahmia',
        rank: 1
      },
      {
        url: 'http://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion',
        title: 'Facebook',
        description: 'Social network',
        provider: 'ahmia',
        rank: 2
      }
    ]
  end

  subject do
    described_class.new(
      query: sample_query,
      results: sample_results,
      total_found: 2,
      provider_used: 'ahmia',
      search_time: 1.5,
      errors: []
    )
  end

  describe '#initialize' do
    it 'sets all attributes correctly' do
      expect(subject.query).to eq(sample_query)
      expect(subject.results).to eq(sample_results)
      expect(subject.total_found).to eq(2)
      expect(subject.provider_used).to eq('ahmia')
      expect(subject.search_time).to eq(1.5)
      expect(subject.errors).to eq([])
    end

    it 'validates onion URLs in results' do
      invalid_results = [{ url: 'http://invalid.com' }]

      result_set = described_class.new(
        query: sample_query,
        results: invalid_results,
        total_found: 1,
        provider_used: 'ahmia',
        search_time: 1.0,
        errors: []
      )

      expect(result_set.errors).not_to be_empty
      expect(result_set.errors.first).to match(/Invalid onion URL/)
    end
  end

  describe '#empty?' do
    it 'returns false when results are present' do
      expect(subject.empty?).to be false
    end

    it 'returns true when results are empty' do
      empty_set = described_class.new(
        query: sample_query,
        results: [],
        total_found: 0,
        provider_used: 'ahmia',
        search_time: 0.5
      )
      expect(empty_set.empty?).to be true
    end
  end

  describe '#has_errors?' do
    it 'returns false when no errors' do
      expect(subject.has_errors?).to be false
    end

    it 'returns true when errors are present' do
      error_set = described_class.new(
        query: sample_query,
        results: sample_results,
        total_found: 2,
        provider_used: 'ahmia',
        search_time: 1.5,
        errors: ['Some error occurred']
      )
      expect(error_set.has_errors?).to be true
    end
  end

  describe '#success?' do
    it 'returns true when no errors and results exist' do
      expect(subject.success?).to be true
    end

    it 'returns false when errors are present' do
      error_set = described_class.new(
        query: sample_query,
        results: sample_results,
        total_found: 2,
        provider_used: 'ahmia',
        search_time: 1.5,
        errors: ['Some error occurred']
      )
      expect(error_set.success?).to be false
    end
  end

  describe '#to_text' do
    it 'returns newline-separated URLs' do
      expected_text = "http://3g2upl4pq6kufc4m.onion\nhttp://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion"
      expect(subject.to_text).to eq(expected_text)
    end

    it 'handles empty results' do
      empty_set = described_class.new(
        query: sample_query,
        results: [],
        total_found: 0,
        provider_used: 'ahmia',
        search_time: 0.5
      )
      expect(empty_set.to_text).to eq('')
    end
  end

  describe '#to_json' do
    it 'returns valid JSON with expected structure' do
      json_output = subject.to_json
      parsed = JSON.parse(json_output)

      expect(parsed).to have_key('status')
      expect(parsed).to have_key('data')
      expect(parsed).to have_key('errors')

      expect(parsed['status']).to eq('success')
      expect(parsed['data']).to have_key('query')
      expect(parsed['data']).to have_key('results')
      expect(parsed['data']).to have_key('total_found')
      expect(parsed['data']).to have_key('provider_used')
      expect(parsed['data']).to have_key('search_time')
    end

    it 'includes all query parameters' do
      json_output = subject.to_json
      parsed = JSON.parse(json_output)

      query_data = parsed['data']['query']
      expect(query_data['query']).to eq('bitcoin')
      expect(query_data['limit']).to eq(10)
      expect(query_data['provider']).to eq('ahmia')
      expect(query_data['format']).to eq('json')
      expect(query_data['timeout']).to eq(30)
    end

    it 'includes all result fields' do
      json_output = subject.to_json
      parsed = JSON.parse(json_output)

      results = parsed['data']['results']
      expect(results.length).to eq(2)

      first_result = results.first
      expect(first_result['url']).to eq('http://3g2upl4pq6kufc4m.onion')
      expect(first_result['title']).to eq('DuckDuckGo')
      expect(first_result['description']).to eq('Search engine')
      expect(first_result['provider']).to eq('ahmia')
      expect(first_result['rank']).to eq(1)
    end
  end

  describe '#to_csv' do
    it 'returns CSV format with headers' do
      csv_output = subject.to_csv
      lines = csv_output.strip.split("\n")

      expect(lines.first).to eq('url,title,description,provider,rank')
      expect(lines.length).to eq(3) # header + 2 data rows
    end

    it 'includes all result data in CSV format' do
      csv_output = subject.to_csv
      parsed = CSV.parse(csv_output)

      headers = parsed[0]
      first_row = parsed[1]
      second_row = parsed[2]

      expect(headers).to eq(['url', 'title', 'description', 'provider', 'rank'])
      expect(first_row[0]).to eq('http://3g2upl4pq6kufc4m.onion')
      expect(first_row[1]).to eq('DuckDuckGo')
      expect(second_row[0]).to eq('http://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion')
      expect(second_row[1]).to eq('Facebook')
    end

    it 'handles special characters in CSV' do
      special_results = [
        {
          url: 'http://3g2upl4pq6kufc4m.onion',
          title: 'Title with "quotes" and, commas',
          description: 'Description with\nnewlines',
          provider: 'ahmia',
          rank: 1
        }
      ]

      special_set = described_class.new(
        query: sample_query,
        results: special_results,
        total_found: 1,
        provider_used: 'ahmia',
        search_time: 1.0
      )

      csv_output = special_set.to_csv
      parsed = CSV.parse(csv_output)

      data_row = parsed[1]
      expect(data_row[1]).to eq('Title with "quotes" and, commas')
      expect(data_row[2]).to eq('Description with\nnewlines')
    end
  end

  describe '#filter_duplicates' do
    it 'removes duplicate URLs' do
      duplicate_results = [
        { url: 'http://3g2upl4pq6kufc4m.onion', title: 'Test 1', provider: 'ahmia', rank: 1 },
        { url: 'http://3g2upl4pq6kufc4m.onion', title: 'Test 2', provider: 'ahmia', rank: 2 },
        { url: 'http://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion', title: 'Other', provider: 'ahmia', rank: 3 }
      ]

      duplicate_set = described_class.new(
        query: sample_query,
        results: duplicate_results,
        total_found: 3,
        provider_used: 'ahmia',
        search_time: 1.0
      )

      filtered = duplicate_set.filter_duplicates
      expect(filtered.results.length).to eq(2)
      expect(filtered.results.map { |r| r[:url] }).to eq(['http://3g2upl4pq6kufc4m.onion', 'http://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion'])
    end
  end

  describe '#sort_by_relevance' do
    it 'sorts results by rank' do
      unsorted_results = [
        { url: 'http://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion', rank: 3 },
        { url: 'http://3g2upl4pq6kufc4m.onion', rank: 1 },
        { url: 'http://duckduckgogg42ts72.onion', rank: 2 }
      ]

      unsorted_set = described_class.new(
        query: sample_query,
        results: unsorted_results,
        total_found: 3,
        provider_used: 'ahmia',
        search_time: 1.0
      )

      sorted = unsorted_set.sort_by_relevance
      sorted_urls = sorted.results.map { |r| r[:url] }
      expect(sorted_urls).to eq(['http://3g2upl4pq6kufc4m.onion', 'http://duckduckgogg42ts72.onion', 'http://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion'])
    end
  end

  describe '#success_rate' do
    it 'returns 100.0 when all URLs are valid onions' do
      expect(subject.success_rate).to eq(100.0)
    end

    it 'returns 0.0 when results are empty' do
      empty_set = described_class.new(
        query: sample_query,
        results: [],
        total_found: 0,
        provider_used: 'ahmia',
        search_time: 0.5
      )
      expect(empty_set.success_rate).to eq(0.0)
    end

    it 'calculates partial success rate' do
      mixed_results = [
        { url: 'http://3g2upl4pq6kufc4m.onion' }, # Valid v2 onion
        { url: 'http://invalid.com' }            # Invalid regular domain
      ]

      mixed_set = described_class.new(
        query: sample_query,
        results: mixed_results,
        total_found: 2,
        provider_used: 'ahmia',
        search_time: 1.0
      )
      expect(mixed_set.success_rate).to eq(50.0)
    end
  end

  describe '#average_rank' do
    it 'calculates average rank correctly' do
      expect(subject.average_rank).to eq(1.5)
    end

    it 'returns 0.0 when results are empty' do
      empty_set = described_class.new(
        query: sample_query,
        results: [],
        total_found: 0,
        provider_used: 'ahmia',
        search_time: 0.5
      )
      expect(empty_set.average_rank).to eq(0.0)
    end

    it 'handles missing rank values' do
      rankless_results = [
        { url: 'http://3g2upl4pq6kufc4m.onion' },
        { url: 'http://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion', rank: 5 }
      ]

      rankless_set = described_class.new(
        query: sample_query,
        results: rankless_results,
        total_found: 2,
        provider_used: 'ahmia',
        search_time: 1.0
      )
      expect(rankless_set.average_rank).to eq(5.0) # Only counts the one with rank
    end
  end
end