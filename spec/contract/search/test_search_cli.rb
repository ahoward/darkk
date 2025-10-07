require 'spec_helper'
require 'json'

RSpec.describe 'Search CLI Contract' do
  let(:cli) { Darkk::CLI.new([]) }

  describe 'search command parameters' do
    context 'with valid query parameter' do
      it 'accepts query parameter' do
        args = ['search', 'bitcoin wallet']
        cli = Darkk::CLI.new(args)

        expect(cli.command).to eq('search')
        expect(cli.query).to eq('bitcoin wallet')
      end

      it 'accepts optional limit flag' do
        args = ['search', 'bitcoin', '--limit', '10']
        cli = Darkk::CLI.new(args)

        expect(cli.command).to eq('search')
        expect(cli.query).to eq('bitcoin')
        expect(cli.limit).to eq(10)
      end

      it 'accepts optional provider flag' do
        args = ['search', 'marketplace', '--provider', 'ahmia']
        cli = Darkk::CLI.new(args)

        expect(cli.command).to eq('search')
        expect(cli.query).to eq('marketplace')
        expect(cli.provider).to eq('ahmia')
      end

      it 'accepts optional format flag' do
        args = ['search', 'drugs', '--format', 'json']
        cli = Darkk::CLI.new(args)

        expect(cli.command).to eq('search')
        expect(cli.query).to eq('drugs')
        expect(cli.format).to eq('json')
      end

      it 'accepts optional timeout flag' do
        args = ['search', 'services', '--timeout', '60']
        cli = Darkk::CLI.new(args)

        expect(cli.command).to eq('search')
        expect(cli.query).to eq('services')
        expect(cli.timeout).to eq(60)
      end

      it 'accepts all optional flags together' do
        args = ['search', 'crypto exchange', '--limit', '5', '--provider', 'duckduckgo', '--format', 'csv', '--timeout', '45']
        cli = Darkk::CLI.new(args)

        expect(cli.command).to eq('search')
        expect(cli.query).to eq('crypto exchange')
        expect(cli.limit).to eq(5)
        expect(cli.provider).to eq('duckduckgo')
        expect(cli.format).to eq('csv')
        expect(cli.timeout).to eq(45)
      end
    end

    context 'parameter validation' do
      it 'requires query parameter' do
        args = ['search']
        expect { Darkk::CLI.new(args) }.to raise_error(/query parameter is required/i)
      end

      it 'validates limit range' do
        args = ['search', 'test', '--limit', '0']
        expect { Darkk::CLI.new(args) }.to raise_error(/limit must be between 1 and 100/i)

        args = ['search', 'test', '--limit', '101']
        expect { Darkk::CLI.new(args) }.to raise_error(/limit must be between 1 and 100/i)
      end

      it 'validates provider options' do
        args = ['search', 'test', '--provider', 'invalid']
        expect { Darkk::CLI.new(args) }.to raise_error(/provider must be one of: ahmia, duckduckgo, auto/i)
      end

      it 'validates format options' do
        args = ['search', 'test', '--format', 'xml']
        expect { Darkk::CLI.new(args) }.to raise_error(/format must be one of: text, json, csv/i)
      end

      it 'validates timeout range' do
        args = ['search', 'test', '--timeout', '0']
        expect { Darkk::CLI.new(args) }.to raise_error(/timeout must be between 1 and 120/i)

        args = ['search', 'test', '--timeout', '121']
        expect { Darkk::CLI.new(args) }.to raise_error(/timeout must be between 1 and 120/i)
      end
    end
  end

  describe 'search command execution' do
    context 'successful search with JSON format' do
      let(:expected_json_structure) do
        {
          'status' => 'success',
          'data' => {
            'query' => {
              'query' => 'bitcoin wallet',
              'limit' => 20,
              'provider' => 'auto',
              'format' => 'json',
              'timeout' => 30
            },
            'results' => [
              {
                'url' => match(/^https?:\/\/[a-z2-7]{16,56}\.onion/),
                'title' => kind_of(String),
                'description' => kind_of(String),
                'provider' => match(/^(ahmia|duckduckgo)$/),
                'rank' => kind_of(Integer)
              }
            ],
            'total_found' => kind_of(Integer),
            'provider_used' => match(/^(ahmia|duckduckgo)$/),
            'search_time' => kind_of(Numeric),
            'errors' => kind_of(Array)
          },
          'errors' => kind_of(Array)
        }
      end

      it 'returns JSON response with correct structure' do
        args = ['search', 'bitcoin wallet', '--format', 'json']
        cli = Darkk::CLI.new(args)

        result = cli.run
        parsed_result = JSON.parse(result)

        expect(parsed_result).to match(expected_json_structure)
        expect(parsed_result['status']).to eq('success')
        expect(parsed_result['data']['query']['query']).to eq('bitcoin wallet')
      end

      it 'validates onion URLs in results' do
        args = ['search', 'marketplace', '--format', 'json']
        cli = Darkk::CLI.new(args)

        result = cli.run
        parsed_result = JSON.parse(result)

        parsed_result['data']['results'].each do |search_result|
          expect(search_result['url']).to match(/^https?:\/\/[a-z2-7]{16,56}\.onion/)
        end
      end

      it 'returns SearchResultSet with all required fields' do
        args = ['search', 'drugs', '--format', 'json']
        cli = Darkk::CLI.new(args)

        result = cli.run
        parsed_result = JSON.parse(result)
        data = parsed_result['data']

        expect(data).to have_key('query')
        expect(data).to have_key('results')
        expect(data).to have_key('total_found')
        expect(data).to have_key('provider_used')
        expect(data).to have_key('search_time')

        # Validate query object structure
        query = data['query']
        expect(query).to have_key('query')
        expect(query).to have_key('limit')
        expect(query).to have_key('provider')
        expect(query).to have_key('format')
        expect(query).to have_key('timeout')
      end
    end

    context 'output format variations' do
      it 'supports text format output' do
        args = ['search', 'bitcoin', '--format', 'text']
        cli = Darkk::CLI.new(args)

        result = cli.run
        lines = result.strip.split("\n")

        lines.each do |line|
          expect(line).to match(/^https?:\/\/[a-z2-7]{16,56}\.onion/)
        end
      end

      it 'supports CSV format output' do
        args = ['search', 'services', '--format', 'csv']
        cli = Darkk::CLI.new(args)

        result = cli.run
        lines = result.strip.split("\n")

        # First line should be headers
        expect(lines.first).to eq('url,title,description,provider,rank')

        # Subsequent lines should contain valid onion URLs
        lines[1..-1].each do |line|
          columns = line.split(',')
          expect(columns[0]).to match(/^https?:\/\/[a-z2-7]{16,56}\.onion/)
        end
      end
    end

    context 'error handling' do
      it 'returns error response for invalid query' do
        args = ['search', '', '--format', 'json']
        cli = Darkk::CLI.new(args)

        result = cli.run
        parsed_result = JSON.parse(result)

        expect(parsed_result['status']).to eq('error')
        expect(parsed_result['errors']).to be_an(Array)
        expect(parsed_result['errors']).not_to be_empty
      end

      it 'handles search provider timeout' do
        args = ['search', 'timeout test', '--timeout', '1', '--format', 'json']
        cli = Darkk::CLI.new(args)

        result = cli.run
        parsed_result = JSON.parse(result)

        if parsed_result['status'] == 'error'
          expect(parsed_result['errors']).to include(match(/timeout/i))
        end
      end

      it 'handles search provider unavailable' do
        args = ['search', 'test', '--provider', 'ahmia', '--format', 'json']
        cli = Darkk::CLI.new(args)

        # Mock provider unavailability
        allow_any_instance_of(Darkk::SearchProvider).to receive(:search).and_raise(Darkk::SearchProviderError, 'Provider unavailable')

        result = cli.run
        parsed_result = JSON.parse(result)

        expect(parsed_result['status']).to eq('error')
        expect(parsed_result['errors']).to include(match(/provider.*unavailable/i))
      end
    end

    context 'empty results handling' do
      it 'handles no results found gracefully' do
        args = ['search', 'nonexistent12345', '--format', 'json']
        cli = Darkk::CLI.new(args)

        result = cli.run
        parsed_result = JSON.parse(result)

        expect(parsed_result['status']).to eq('success')
        expect(parsed_result['data']['results']).to eq([])
        expect(parsed_result['data']['total_found']).to eq(0)
      end
    end

    context 'parameter defaults' do
      it 'uses default values when optional parameters not specified' do
        args = ['search', 'default test', '--format', 'json']
        cli = Darkk::CLI.new(args)

        result = cli.run
        parsed_result = JSON.parse(result)
        data = parsed_result['data']

        expect(data['query']['limit']).to eq(20)
        expect(data['query']['provider']).to eq('auto')
        expect(data['query']['timeout']).to eq(30)
      end
    end
  end
end