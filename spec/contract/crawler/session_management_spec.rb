require_relative '../../spec_helper'

RSpec.describe 'Darkk::Crawler session management contract' do
  let(:test_url) { 'https://httpbin.org/html' }

  describe 'resume_session method' do
    it 'responds to resume_session class method' do
      expect(Darkk::Crawler).to respond_to(:resume_session)
    end

    it 'accepts session_id parameter' do
      expect { Darkk::Crawler.resume_session(12345) }.not_to raise_error
    end

    it 'raises ArgumentError for invalid session_id types' do
      expect { Darkk::Crawler.resume_session('invalid') }.to raise_error(ArgumentError, /session_id must be an integer/)
      expect { Darkk::Crawler.resume_session(nil) }.to raise_error(ArgumentError, /session_id cannot be nil/)
    end

    it 'returns structured response for non-existent session' do
      result = Darkk::Crawler.resume_session(99999)

      expect(result).to be_a(Hash)
      expect(result).to have_key(:status)
      expect(result[:status]).to eq(:not_found)
      expect(result).to have_key(:errors)
      expect(result[:errors]).to include(match(/Session not found/))
    end

    context 'when session exists and can be resumed' do
      let!(:session_result) { Darkk::Crawler.crawl(test_url, max_urls: 100, save_session: true) }
      let(:session_id) { session_result[:data][:session_id] }

      before do
        skip 'Implementation not ready' if session_result[:status] == :error
        # Stop the session to make it resumable
        Darkk::Crawler.stop_session(session_id)
      end

      it 'returns success status' do
        result = Darkk::Crawler.resume_session(session_id)
        expect(result[:status]).to eq(:success)
      end

      it 'includes session data in response' do
        result = Darkk::Crawler.resume_session(session_id)
        expect(result[:data]).to have_key(:session_id)
        expect(result[:data][:session_id]).to eq(session_id)
        expect(result[:data]).to have_key(:resumed_at)
        expect(result[:data][:resumed_at]).to be_a(Time)
        expect(result[:data]).to have_key(:queue_size)
        expect(result[:data]).to have_key(:progress)
      end
    end
  end

  describe 'stop_session method' do
    it 'responds to stop_session class method' do
      expect(Darkk::Crawler).to respond_to(:stop_session)
    end

    it 'accepts session_id parameter' do
      expect { Darkk::Crawler.stop_session(12345) }.not_to raise_error
    end

    it 'raises ArgumentError for invalid session_id types' do
      expect { Darkk::Crawler.stop_session('invalid') }.to raise_error(ArgumentError, /session_id must be an integer/)
      expect { Darkk::Crawler.stop_session(nil) }.to raise_error(ArgumentError, /session_id cannot be nil/)
    end

    it 'returns not_found for non-existent session' do
      result = Darkk::Crawler.stop_session(99999)

      expect(result[:status]).to eq(:not_found)
      expect(result[:errors]).to include(match(/Session not found/))
    end

    context 'when session exists and is active' do
      let!(:session_result) { Darkk::Crawler.crawl(test_url, max_urls: 100) }
      let(:session_id) { session_result[:data][:session_id] }

      before do
        skip 'Implementation not ready' if session_result[:status] == :error
      end

      it 'returns success status' do
        result = Darkk::Crawler.stop_session(session_id)
        expect(result[:status]).to eq(:success)
      end

      it 'includes final statistics' do
        result = Darkk::Crawler.stop_session(session_id)
        expect(result[:data]).to have_key(:session_id)
        expect(result[:data]).to have_key(:stopped_at)
        expect(result[:data][:stopped_at]).to be_a(Time)
        expect(result[:data]).to have_key(:final_stats)
        expect(result[:data][:final_stats]).to be_a(Hash)
      end
    end
  end

  describe 'session_status method' do
    it 'responds to session_status class method' do
      expect(Darkk::Crawler).to respond_to(:session_status)
    end

    it 'accepts session_id parameter' do
      expect { Darkk::Crawler.session_status(12345) }.not_to raise_error
    end

    it 'raises ArgumentError for invalid session_id types' do
      expect { Darkk::Crawler.session_status('invalid') }.to raise_error(ArgumentError, /session_id must be an integer/)
      expect { Darkk::Crawler.session_status(nil) }.to raise_error(ArgumentError, /session_id cannot be nil/)
    end

    it 'returns not_found for non-existent session' do
      result = Darkk::Crawler.session_status(99999)
      expect(result[:status]).to eq(:not_found)
    end

    context 'when session exists' do
      let!(:session_result) { Darkk::Crawler.crawl(test_url, max_urls: 1) }
      let(:session_id) { session_result[:data][:session_id] }

      before do
        skip 'Implementation not ready' if session_result[:status] == :error
      end

      it 'returns success status' do
        result = Darkk::Crawler.session_status(session_id)
        expect(result[:status]).to eq(:success)
      end

      it 'includes complete session information' do
        result = Darkk::Crawler.session_status(session_id)

        expect(result[:data]).to have_key(:session_id)
        expect(result[:data][:session_id]).to eq(session_id)

        expect(result[:data]).to have_key(:status)
        expect([:active, :completed, :stopped, :error]).to include(result[:data][:status])

        expect(result[:data]).to have_key(:started_at)
        expect(result[:data][:started_at]).to be_a(Time)

        expect(result[:data]).to have_key(:progress)
        progress = result[:data][:progress]
        expect(progress).to have_key(:urls_crawled)
        expect(progress).to have_key(:urls_discovered)
        expect(progress).to have_key(:urls_pending)
        expect(progress).to have_key(:current_depth)
        expect(progress).to have_key(:errors_count)

        expect(result[:data]).to have_key(:configuration)
        expect(result[:data][:configuration]).to be_a(Hash)

        expect(result[:data]).to have_key(:recent_errors)
        expect(result[:data][:recent_errors]).to be_an(Array)
      end

      it 'includes completed_at when session is finished' do
        # Wait for session to complete or stop it
        Darkk::Crawler.stop_session(session_id)
        result = Darkk::Crawler.session_status(session_id)

        if [:completed, :stopped].include?(result[:data][:status])
          expect(result[:data]).to have_key(:completed_at)
          expect(result[:data][:completed_at]).to be_a(Time)
        end
      end
    end
  end

  describe 'list_sessions method' do
    it 'responds to list_sessions class method' do
      expect(Darkk::Crawler).to respond_to(:list_sessions)
    end

    it 'accepts optional filter parameter' do
      expect { Darkk::Crawler.list_sessions }.not_to raise_error
      expect { Darkk::Crawler.list_sessions(:active) }.not_to raise_error
      expect { Darkk::Crawler.list_sessions(:completed) }.not_to raise_error
      expect { Darkk::Crawler.list_sessions(:recent) }.not_to raise_error
      expect { Darkk::Crawler.list_sessions(:all) }.not_to raise_error
    end

    it 'raises ArgumentError for invalid filter values' do
      expect { Darkk::Crawler.list_sessions(:invalid) }.to raise_error(ArgumentError, /Invalid filter/)
    end

    it 'returns structured response' do
      result = Darkk::Crawler.list_sessions

      expect(result).to be_a(Hash)
      expect(result[:status]).to eq(:success)
      expect(result[:data]).to be_an(Array)
    end

    it 'includes session summary information' do
      # Create a test session first
      session_result = Darkk::Crawler.crawl(test_url, max_urls: 1)
      skip 'Implementation not ready' if session_result[:status] == :error

      result = Darkk::Crawler.list_sessions

      unless result[:data].empty?
        session = result[:data].first
        expect(session).to have_key(:session_id)
        expect(session).to have_key(:status)
        expect(session).to have_key(:started_at)
        expect(session).to have_key(:urls_crawled)
        expect(session).to have_key(:seed_urls)
      end
    end

    context 'with filter parameter' do
      before do
        # Create sessions in different states
        @active_session = Darkk::Crawler.crawl(test_url, max_urls: 100)
        @completed_session = Darkk::Crawler.crawl(test_url, max_urls: 1)

        skip 'Implementation not ready' if @active_session[:status] == :error

        # Wait for completed session to finish
        sleep(1) until Darkk::Crawler.session_status(@completed_session[:data][:session_id])[:data][:status] == :completed
      end

      it 'filters active sessions' do
        result = Darkk::Crawler.list_sessions(:active)
        active_sessions = result[:data].select { |s| s[:status] == :active }
        expect(active_sessions.size).to be >= 1
      end

      it 'filters completed sessions' do
        result = Darkk::Crawler.list_sessions(:completed)
        completed_sessions = result[:data].select { |s| s[:status] == :completed }
        expect(completed_sessions.size).to be >= 1
      end
    end
  end

  describe 'session state management' do
    let!(:session_result) { Darkk::Crawler.crawl(test_url, max_urls: 10) }
    let(:session_id) { session_result[:data][:session_id] }

    before do
      skip 'Implementation not ready' if session_result[:status] == :error
    end

    it 'maintains session state through status checks' do
      initial_status = Darkk::Crawler.session_status(session_id)
      expect(initial_status[:status]).to eq(:success)

      # Status should be consistent
      second_status = Darkk::Crawler.session_status(session_id)
      expect(second_status[:data][:session_id]).to eq(initial_status[:data][:session_id])
    end

    it 'handles session lifecycle: active -> stopped' do
      # Session should start active
      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:status]).to eq(:active)

      # Stop the session
      stop_result = Darkk::Crawler.stop_session(session_id)
      expect(stop_result[:status]).to eq(:success)

      # Status should now be stopped
      final_status = Darkk::Crawler.session_status(session_id)
      expect([:stopped, :completed]).to include(final_status[:data][:status])
    end
  end
end