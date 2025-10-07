require 'spec_helper'

RSpec.describe 'CLI Interface' do
  it 'parses scrape command with single URL' do
    args = ['scrape', 'http://example.onion']
    
    cli = Darkk::CLI.new(args)
    
    expect(cli.command).to eq('scrape')
    expect(cli.urls).to eq(['http://example.onion'])
  end

  it 'parses scrape command with file option' do
    args = ['scrape', '--file', 'urls.txt']
    
    cli = Darkk::CLI.new(args)
    
    expect(cli.command).to eq('scrape')
    expect(cli.file_path).to eq('urls.txt')
  end

  it 'shows help when no arguments provided' do
    cli = Darkk::CLI.new([])
    
    expect(cli.command).to eq('help')
  end
end