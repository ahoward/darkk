require_relative '../../spec_helper'

RSpec.describe 'darkk crawl CLI command contract' do
  let(:cli) { Darkk::CLI.new }
  let(:test_url) { 'https://httpbin.org/html' }
  let(:output) { StringIO.new }
  let(:error_output) { StringIO.new }

  before do
    allow($stdout).to receive(:write) { |data| output.write(data) }
    allow($stderr).to receive(:write) { |data| error_output.write(data) }
  end

  describe 'basic command structure' do
    it 'accepts crawl subcommand' do
      expect { cli.parse(['crawl', '--help']) }.not_to raise_error
    end

    it 'requires seed URL or file' do
      expect { cli.parse(['crawl']) }.to raise_error(/Must provide either seed_url or --file/)
    end

    it 'accepts single seed URL argument' do
      expect { cli.parse(['crawl', test_url]) }.not_to raise_error
    end

    it 'accepts --file argument' do
      expect { cli.parse(['crawl', '--file', 'urls.txt']) }.not_to raise_error
    end
  end

  describe 'crawl limit options' do
    it 'accepts --depth option' do
      expect { cli.parse(['crawl', test_url, '--depth', '3']) }.not_to raise_error
    end

    it 'validates depth range (1-10)' do
      expect { cli.parse(['crawl', test_url, '--depth', '0']) }.to raise_error(/depth must be between 1 and 10/)
      expect { cli.parse(['crawl', test_url, '--depth', '15']) }.to raise_error(/depth must be between 1 and 10/)
    end

    it 'accepts --breadth option' do
      expect { cli.parse(['crawl', test_url, '--breadth', '50']) }.not_to raise_error
    end

    it 'validates breadth range (1-1000)' do
      expect { cli.parse(['crawl', test_url, '--breadth', '0']) }.to raise_error(/breadth must be between 1 and 1000/)
      expect { cli.parse(['crawl', test_url, '--breadth', '1500']) }.to raise_error(/breadth must be between 1 and 1000/)
    end

    it 'accepts --max-urls option' do
      expect { cli.parse(['crawl', test_url, '--max-urls', '100']) }.not_to raise_error
    end

    it 'accepts --max-time option' do
      expect { cli.parse(['crawl', test_url, '--max-time', '300']) }.not_to raise_error
    end

    it 'validates max-time minimum (60 seconds)' do
      expect { cli.parse(['crawl', test_url, '--max-time', '30']) }.to raise_error(/max-time must be at least 60 seconds/)
    end
  end

  describe 'concurrency options' do
    it 'accepts --workers option' do
      expect { cli.parse(['crawl', test_url, '--workers', '3']) }.not_to raise_error
    end

    it 'validates workers range (1-20)' do
      expect { cli.parse(['crawl', test_url, '--workers', '0']) }.to raise_error(/workers must be between 1 and 20/)
      expect { cli.parse(['crawl', test_url, '--workers', '25']) }.to raise_error(/workers must be between 1 and 20/)
    end

    it 'accepts --delay option' do
      expect { cli.parse(['crawl', test_url, '--delay', '1.5']) }.not_to raise_error
    end
  end

  describe 'behavior options' do
    it 'accepts --respect-robots flag' do
      expect { cli.parse(['crawl', test_url, '--respect-robots']) }.not_to raise_error
    end

    it 'accepts --follow-external flag' do
      expect { cli.parse(['crawl', test_url, '--follow-external']) }.not_to raise_error
    end

    it 'accepts --include-pattern option' do
      expect { cli.parse(['crawl', test_url, '--include-pattern', '.*\.html$']) }.not_to raise_error
    end

    it 'accepts --exclude-pattern option' do
      expect { cli.parse(['crawl', test_url, '--exclude-pattern', '.*\.(jpg|png)$']) }.not_to raise_error
    end
  end

  describe 'output options' do
    it 'accepts --format option with valid values' do
      %w[text json csv].each do |format|
        expect { cli.parse(['crawl', test_url, '--format', format]) }.not_to raise_error
      end
    end

    it 'rejects invalid format values' do
      expect { cli.parse(['crawl', test_url, '--format', 'xml']) }.to raise_error(/Invalid format/)
    end

    it 'accepts --output option' do
      expect { cli.parse(['crawl', test_url, '--output', 'results.json']) }.not_to raise_error
    end

    it 'accepts --progress flag' do
      expect { cli.parse(['crawl', test_url, '--progress']) }.not_to raise_error
    end

    it 'accepts --verbose flag' do
      expect { cli.parse(['crawl', test_url, '--verbose']) }.not_to raise_error
    end
  end

  describe 'session management options' do
    it 'accepts --session-id option' do
      expect { cli.parse(['crawl', '--session-id', '12345']) }.not_to raise_error
    end

    it 'accepts --save-session flag' do
      expect { cli.parse(['crawl', test_url, '--save-session']) }.not_to raise_error
    end

    it 'accepts --list-sessions flag' do
      expect { cli.parse(['crawl', '--list-sessions']) }.not_to raise_error
    end
  end

  describe 'URL validation' do
    it 'accepts valid HTTP URLs' do
      expect { cli.parse(['crawl', 'http://example.com']) }.not_to raise_error
    end

    it 'accepts valid HTTPS URLs' do
      expect { cli.parse(['crawl', 'https://example.com']) }.not_to raise_error
    end

    it 'accepts onion URLs' do
      expect { cli.parse(['crawl', 'https://example.onion']) }.not_to raise_error
    end

    it 'rejects invalid URLs' do
      expect { cli.parse(['crawl', 'not-a-url']) }.to raise_error(/Invalid URL format/)
    end

    it 'rejects URLs with unsupported schemes' do
      expect { cli.parse(['crawl', 'ftp://example.com']) }.to raise_error(/Unsupported URL scheme/)
    end
  end

  describe 'output format contracts' do
    context 'when format is text' do
      it 'outputs human-readable format to stdout' do
        # This test will fail until implementation exists
        expect {
          cli.run(['crawl', test_url, '--format', 'text', '--max-urls', '1'])
        }.to output(/Crawl Session:/).to_stdout
      end
    end

    context 'when format is json' do
      it 'outputs valid JSON to stdout' do
        # This test will fail until implementation exists
        cli.run(['crawl', test_url, '--format', 'json', '--max-urls', '1'])
        json_output = output.string
        expect { JSON.parse(json_output) }.not_to raise_error
      end
    end

    context 'when format is csv' do
      it 'outputs CSV headers' do
        # This test will fail until implementation exists
        cli.run(['crawl', test_url, '--format', 'csv', '--max-urls', '1'])
        csv_output = output.string
        expect(csv_output).to include('url,depth,status,content_type')
      end
    end
  end

  describe 'session management contracts' do
    context 'when --list-sessions is used' do
      it 'displays active and recent sessions' do
        # This test will fail until implementation exists
        cli.run(['crawl', '--list-sessions'])
        list_output = output.string
        expect(list_output).to match(/Active Sessions:|No active sessions/)
      end
    end

    context 'when --session-id is used' do
      it 'attempts to resume specified session' do
        # This test will fail until implementation exists
        expect {
          cli.run(['crawl', '--session-id', '99999'])
        }.to raise_error(/Session not found: 99999/)
      end
    end
  end

  describe 'progress reporting contracts' do
    context 'when --progress flag is used' do
      it 'outputs progress to stderr' do
        # This test will fail until implementation exists
        cli.run(['crawl', test_url, '--progress', '--max-urls', '1'])
        progress_output = error_output.string
        expect(progress_output).to match(/Crawl started|Queue:|completed/)
      end
    end
  end
end