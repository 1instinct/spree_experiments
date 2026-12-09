require 'spec_helper'

RSpec.describe Spree::Audience, type: :model do
  def audience(rules)
    described_class.new(name: 'Legal professionals', rules: rules)
  end

  it 'is valid with no rules' do
    expect(audience([])).to be_valid
  end

  it 'accepts every allowed op' do
    %w[eq neq in gte lt].each do |op|
      rule = { 'attribute' => 'platform', 'op' => op, 'value' => 'ios' }
      expect(audience([rule])).to be_valid, "expected op #{op} to be valid"
    end
  end

  it 'rejects an op outside the allowed list' do
    a = audience([{ 'attribute' => 'platform', 'op' => 'contains', 'value' => 'ios' }])
    expect(a).not_to be_valid
    expect(a.errors[:rules]).not_to be_empty
  end

  it 'rejects an attribute outside the allowed list' do
    a = audience([{ 'attribute' => 'shoe_size', 'op' => 'eq', 'value' => '9' }])
    expect(a).not_to be_valid
    expect(a.errors[:rules]).not_to be_empty
  end

  it 'rejects rules that are not a list of objects' do
    expect(audience('nope')).not_to be_valid
    expect(audience(['nope'])).not_to be_valid
  end

  it 'requires a name' do
    expect(described_class.new(name: '', rules: [])).not_to be_valid
  end
end
