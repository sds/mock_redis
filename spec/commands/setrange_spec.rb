require 'spec_helper'

RSpec.describe '#setrange(key, offset, value)' do
  before do
    @key = 'mock-redis-test:setrange'
    @redises.set(@key, 'This is a string')
  end

  it "returns the string's new length" do
    expect(@redises.setrange(@key, 0, 'That')).to eq(16)
  end

  it 'updates part of the string' do
    @redises.setrange(@key, 0, 'That')
    expect(@redises.get(@key)).to eq('That is a string')
  end

  it 'zero-pads the string if necessary' do
    @redises.setrange(@key, 20, 'X')
    expect(@redises.get(@key)).to eq("This is a string\000\000\000\000X")
  end

  it 'stores things as strings' do
    other_key = 'mock-redis-test:setrange-other-key'
    @redises.setrange(other_key, 0, 1)
    expect(@redises.get(other_key)).to eq('1')
  end

  it 'counts the offset and the returned length in bytes' do
    @redises.set(@key, '日本語')
    expect(@redises.setrange(@key, 3, '月')).to eq(9)
    expect(@redises.get(@key)).to eq('日月語')
  end

  it 'overwrites as many bytes as the value has' do
    @redises.set(@key, 'abcdefgh')
    expect(@redises.setrange(@key, 1, '日本')).to eq(8)
    expect(@redises.get(@key)).to eq('a日本h')
  end

  it 'zero-pads multibyte strings to the offset in bytes' do
    @redises.set(@key, '日本')
    expect(@redises.setrange(@key, 8, 'X')).to eq(9)
    expect(@redises.get(@key)).to eq("日本\000\000X")
  end

  it_should_behave_like 'a string-only command'
end
