require 'spec_helper'

RSpec.describe '#setbit(key, offset)' do
  before do
    Encoding.default_external = 'UTF-8'
    @key = 'mock-redis-test:setbit'
    @redises.set(@key, 'h') # ASCII 0x68
  end

  it "returns the original stored bit's value" do
    expect(@redises.setbit(@key, 0, 1)).to eq(0)
    expect(@redises.setbit(@key, 1, 1)).to eq(1)
  end

  it 'sets the bit within the string' do
    @redises.setbit(@key, 7, 1)
    expect(@redises.get(@key)).to eq('i')  # ASCII 0x69
  end

  it 'unsets the bit within the string' do
    @redises.setbit(@key, 1, 0)
    expect(@redises.get(@key)).to eq('(')  # ASCII 0x28
  end

  it 'does the right thing with multibyte characters' do
    @redises.set(@key, '€99.94') # the euro sign is 3 bytes wide in UTF-8
    expect(@redises.setbit(@key, 63, 1)).to eq(0)
    expect(@redises.get(@key)).to eq('€99.95')
  end

  it 'expands the string if necessary' do
    @redises.setbit(@key, 9, 1)
    expect(@redises.get(@key)).to eq('h@')
  end

  it 'sets added bits to 0' do
    @redises.setbit(@key, 17, 1)
    expect(@redises.get(@key)).to eq("h\000@")
  end

  it 'expands multibyte strings to the offset in bytes' do
    @redises.set(@key, '€')
    @redises.setbit(@key, 33, 1)
    expect(@redises.get(@key)).to eq("€\000@")
  end

  it 'changes a single byte of a multibyte character' do
    @redises.set(@key, '€')
    @redises.setbit(@key, 23, 1)
    expect(@redises.get(@key)).to eq('₭')
    @redises.setbit(@key, 0, 0)
    expect(@redises.get(@key)).to eq("b\x82\xAD".b)
  end

  it 'works after appending to binary data' do
    @redises.set(@key, "\xC2\x80".b)
    @redises.append(@key, 'x')
    @redises.setbit(@key, 7, 1)
    expect(@redises.get(@key)).to eq("\u00C0x")
  end

  it 'treats missing keys as empty strings' do
    @redises.del(@key)
    @redises.setbit(@key, 1, 1)
    expect(@redises.get(@key)).to eq('@')
  end

  it 'sets and retrieves bits' do
    @redises.setbit(@key, 22, 1)
    expect(@redises.getbit(@key, 22)).to eq(1)
    @redises.setbit(@key, 23, 0)
    expect(@redises.getbit(@key, 23)).to eq(0)
  end

  it_should_behave_like 'a string-only command', Redis::CommandError
end
