require 'spec_helper'

RSpec.describe '#append(key, value)' do
  before { @key = 'mock-redis-test:append' }

  it 'returns the new length of the string' do
    @redises.set(@key, 'porkchop')
    expect(@redises.append(@key, 'sandwiches')).to eq(18)
  end

  it 'appends value to the previously-stored value' do
    @redises.set(@key, 'porkchop')
    @redises.append(@key, 'sandwiches')

    expect(@redises.get(@key)).to eq('porkchopsandwiches')
  end

  it 'treats a missing key as an empty string' do
    @redises.append(@key, 'foo')
    expect(@redises.get(@key)).to eq('foo')
  end

  it 'returns the new length in bytes' do
    @redises.set(@key, '日本')
    expect(@redises.append(@key, '語')).to eq(9)
    expect(@redises.get(@key)).to eq('日本語')
  end

  it 'appends numbers as strings' do
    @redises.set(@key, 'a')
    expect(@redises.append(@key, 65)).to eq(3)
    expect(@redises.append(@key, 1.5)).to eq(6)
    expect(@redises.get(@key)).to eq('a651.5')
  end

  it 'appends binary data to a multibyte string' do
    @redises.set(@key, '日本')
    expect(@redises.append(@key, "\xFF\x00".b)).to eq(8)
    expect(@redises.get(@key)).to eq("日本\xFF\x00".b)
  end

  it 'does not modify the string passed to set' do
    value = 'foo'.dup
    @redises.set(@key, value)
    @redises.append(@key, 'bar')
    expect(value).to eq('foo')
  end

  it 'raises an error for unsupported types' do
    expect { @redises.append(@key, nil) }.to raise_error(TypeError)
  end

  it_should_behave_like 'a string-only command'
end
