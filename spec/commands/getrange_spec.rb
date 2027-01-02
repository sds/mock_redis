require 'spec_helper'

RSpec.describe '#getrange(key, start, stop)' do
  before do
    @key = 'mock-redis-test:getrange'
    @redises.set(@key, 'This is a string')
  end

  it 'returns a substring' do
    expect(@redises.getrange(@key, 0, 3)).to eq('This')
  end

  it 'works with negative indices' do
    expect(@redises.getrange(@key, -3, -1)).to eq('ing')
  end

  it 'limits the result to the actual length of the string' do
    expect(@redises.getrange(@key, 10, 100)).to eq('string')
  end

  it 'returns an empty string when the range is past the end' do
    expect(@redises.getrange(@key, 16, 20)).to eq('')
    expect(@redises.getrange(@key, 17, 20)).to eq('')
  end

  it 'returns an empty string when start is after stop' do
    expect(@redises.getrange(@key, 3, 1)).to eq('')
    expect(@redises.getrange(@key, -1, -3)).to eq('')
    expect(@redises.getrange(@key, -100, -200)).to eq('')
  end

  it 'treats negative indices before the beginning as the first byte' do
    expect(@redises.getrange(@key, -100, 3)).to eq('This')
    expect(@redises.getrange(@key, 0, -100)).to eq('T')
  end

  it 'returns an empty string for a nonexistent key' do
    expect(@redises.getrange('mock-redis-test:does-not-exist', 1, 2)).to eq('')
  end

  it 'counts the range in bytes' do
    @redises.set(@key, '日本語')
    expect(@redises.getrange(@key, 0, 2)).to eq('日')
    expect(@redises.getrange(@key, -3, -1)).to eq('語')
    expect(@redises.getrange(@key, 0, 0)).to eq("\xE6".b)
  end

  it_should_behave_like 'a string-only command'
end
