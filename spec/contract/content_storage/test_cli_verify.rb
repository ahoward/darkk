require 'spec_helper'

RSpec.describe 'CLI Content Storage Verify Command' do
  describe 'verify command parsing' do
    it 'parses verify command with id parameter' do
      args = ['content-storage', 'verify', '--id', '123']

      cli = Darkk::CLI.new(args)

      expect(cli.command).to eq('content-storage')
      expect(cli.subcommand).to eq('verify')
      expect(cli.options[:id]).to eq(123)
      expect(cli.options[:all]).to be_falsy
      expect(cli.options[:format]).to eq('human') # default format
    end

    it 'parses verify command with all parameter' do
      args = ['content-storage', 'verify', '--all']

      cli = Darkk::CLI.new(args)

      expect(cli.command).to eq('content-storage')
      expect(cli.subcommand).to eq('verify')
      expect(cli.options[:all]).to be true
      expect(cli.options[:id]).to be_nil
      expect(cli.options[:format]).to eq('human') # default format
    end

    it 'parses verify command with format option' do
      args = ['content-storage', 'verify', '--all', '--format', 'json']

      cli = Darkk::CLI.new(args)

      expect(cli.command).to eq('content-storage')
      expect(cli.subcommand).to eq('verify')
      expect(cli.options[:format]).to eq('json')
    end

    it 'requires either id or all parameter' do
      args = ['content-storage', 'verify']

      expect {
        cli = Darkk::CLI.new(args)
        cli.validate!
      }.to raise_error(ArgumentError, /must specify either --id or --all/)
    end

    it 'rejects both id and all parameters together' do
      args = ['content-storage', 'verify', '--id', '123', '--all']

      expect {
        cli = Darkk::CLI.new(args)
        cli.validate!
      }.to raise_error(ArgumentError, /cannot specify both --id and --all/)
    end
  end

  describe 'verify command execution' do
    let(:mock_storage) { double('ContentStorage') }

    before do
      allow(Darkk::ContentStorage).to receive(:new).and_return(mock_storage)
    end

    context 'with id parameter' do
      it 'executes verify for specific content item' do
        verification_result = {
          status: 'success',
          data: {
            total_checked: 1,
            valid_count: 1,
            invalid_count: 0,
            invalid_items: []
          },
          errors: []
        }

        expect(mock_storage).to receive(:verify_content).with(id: 123).and_return(verification_result)

        cli = Darkk::CLI.new(['content-storage', 'verify', '--id', '123'])
        result = cli.execute

        expect(result[:status]).to eq('success')
        expect(result[:data][:total_checked]).to eq(1)
        expect(result[:data][:valid_count]).to eq(1)
        expect(result[:data][:invalid_count]).to eq(0)
      end

      it 'returns error for non-existent content' do
        verification_result = {
          status: 'error',
          data: nil,
          errors: ['Content with ID 999 not found']
        }

        expect(mock_storage).to receive(:verify_content).with(id: 999).and_return(verification_result)

        cli = Darkk::CLI.new(['content-storage', 'verify', '--id', '999'])
        result = cli.execute

        expect(result[:status]).to eq('error')
        expect(result[:errors]).to include('Content with ID 999 not found')
      end
    end

    context 'with all parameter' do
      it 'executes verify for all content items' do
        verification_result = {
          status: 'warning',
          data: {
            total_checked: 3,
            valid_count: 2,
            invalid_count: 1,
            invalid_items: [
              {
                id: 2,
                url: 'http://example.onion/broken',
                error: 'Checksum mismatch: expected abc123, got def456'
              }
            ]
          },
          errors: []
        }

        expect(mock_storage).to receive(:verify_content).with(all: true).and_return(verification_result)

        cli = Darkk::CLI.new(['content-storage', 'verify', '--all'])
        result = cli.execute

        expect(result[:status]).to eq('warning')
        expect(result[:data][:total_checked]).to eq(3)
        expect(result[:data][:valid_count]).to eq(2)
        expect(result[:data][:invalid_count]).to eq(1)
        expect(result[:data][:invalid_items].length).to eq(1)
        expect(result[:data][:invalid_items].first[:id]).to eq(2)
        expect(result[:data][:invalid_items].first[:error]).to match(/Checksum mismatch/)
      end

      it 'handles verification of empty database' do
        verification_result = {
          status: 'success',
          data: {
            total_checked: 0,
            valid_count: 0,
            invalid_count: 0,
            invalid_items: []
          },
          errors: []
        }

        expect(mock_storage).to receive(:verify_content).with(all: true).and_return(verification_result)

        cli = Darkk::CLI.new(['content-storage', 'verify', '--all'])
        result = cli.execute

        expect(result[:status]).to eq('success')
        expect(result[:data][:total_checked]).to eq(0)
      end
    end

    context 'output formatting' do
      let(:verification_result) do
        {
          status: 'warning',
          data: {
            total_checked: 2,
            valid_count: 1,
            invalid_count: 1,
            invalid_items: [
              {
                id: 5,
                url: 'http://example.onion/corrupt',
                error: 'File not found on disk'
              }
            ]
          },
          errors: []
        }
      end

      before do
        allow(mock_storage).to receive(:verify_content).and_return(verification_result)
      end

      it 'formats output as JSON when format=json' do
        cli = Darkk::CLI.new(['content-storage', 'verify', '--all', '--format', 'json'])
        result = cli.execute

        expect(result[:format]).to eq('json')
        # The CLI should return structured data that can be formatted as JSON
        expect(result[:data]).to be_a(Hash)
        expect(result[:data][:total_checked]).to eq(2)
      end

      it 'formats output as human-readable when format=human' do
        cli = Darkk::CLI.new(['content-storage', 'verify', '--all', '--format', 'human'])
        result = cli.execute

        expect(result[:format]).to eq('human')
        # The CLI should return structured data that can be formatted for human reading
        expect(result[:data]).to be_a(Hash)
        expect(result[:data][:invalid_items].length).to eq(1)
      end

      it 'defaults to human format when no format specified' do
        cli = Darkk::CLI.new(['content-storage', 'verify', '--all'])
        result = cli.execute

        expect(result[:format]).to eq('human')
      end
    end

    context 'error conditions' do
      it 'handles storage system errors gracefully' do
        expect(mock_storage).to receive(:verify_content).and_raise(StandardError, 'Database connection failed')

        cli = Darkk::CLI.new(['content-storage', 'verify', '--all'])
        result = cli.execute

        expect(result[:status]).to eq('error')
        expect(result[:errors]).to include('Database connection failed')
      end

      it 'validates format parameter values' do
        expect {
          cli = Darkk::CLI.new(['content-storage', 'verify', '--all', '--format', 'xml'])
          cli.validate!
        }.to raise_error(ArgumentError, /invalid format: xml/)
      end

      it 'validates id parameter as positive integer' do
        expect {
          cli = Darkk::CLI.new(['content-storage', 'verify', '--id', '-1'])
          cli.validate!
        }.to raise_error(ArgumentError, /id must be a positive integer/)
      end

      it 'validates id parameter as numeric' do
        expect {
          cli = Darkk::CLI.new(['content-storage', 'verify', '--id', 'abc'])
          cli.validate!
        }.to raise_error(ArgumentError, /id must be a positive integer/)
      end
    end
  end
end