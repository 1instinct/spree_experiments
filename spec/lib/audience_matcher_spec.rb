require 'spec_helper'

RSpec.describe SpreeExperiments::AudienceMatcher do
  def audience(*rules)
    Spree::Audience.new(name: 'a', rules: rules)
  end

  def rule(attribute, op, value)
    { 'attribute' => attribute, 'op' => op, 'value' => value }
  end

  let(:attrs) do
    { 'platform' => 'ios', 'app_version' => '2.10.0', 'locale' => 'en', 'tags' => %w[beta_tester beta] }
  end

  it 'matches everyone when the audience is nil' do
    expect(described_class.match?(nil, attrs)).to be true
  end

  it 'matches everyone when there are no rules' do
    expect(described_class.match?(audience, {})).to be true
  end

  it 'supports eq and neq' do
    expect(described_class.match?(audience(rule('platform', 'eq', 'ios')), attrs)).to be true
    expect(described_class.match?(audience(rule('platform', 'eq', 'android')), attrs)).to be false
    expect(described_class.match?(audience(rule('platform', 'neq', 'android')), attrs)).to be true
    expect(described_class.match?(audience(rule('platform', 'neq', 'ios')), attrs)).to be false
  end

  it 'supports in' do
    expect(described_class.match?(audience(rule('locale', 'in', %w[en fr])), attrs)).to be true
    expect(described_class.match?(audience(rule('locale', 'in', %w[de fr])), attrs)).to be false
  end

  it 'compares app_version as versions, not strings' do
    expect(described_class.match?(audience(rule('app_version', 'gte', '2.9.0')), attrs)).to be true
    expect(described_class.match?(audience(rule('app_version', 'gte', '2.1.0')), attrs)).to be true
    expect(described_class.match?(audience(rule('app_version', 'lt', '2.9.0')), attrs)).to be false
    expect(described_class.match?(audience(rule('app_version', 'lt', '3.0.0')), attrs)).to be true
  end

  it 'does not raise on malformed versions' do
    bad = attrs.merge('app_version' => 'not-a-version!')
    expect(described_class.match?(audience(rule('app_version', 'gte', '1.0.0')), bad)).to be false
    expect(described_class.match?(audience(rule('app_version', 'gte', 'zzz')), attrs)).to be false
  end

  it 'compares other attributes numerically only when both are numeric' do
    expect(described_class.match?(audience(rule('locale', 'gte', '1')), 'locale' => '5')).to be true
    expect(described_class.match?(audience(rule('locale', 'lt', '1')), 'locale' => '5')).to be false
    expect(described_class.match?(audience(rule('locale', 'gte', '1')), 'locale' => 'en')).to be false
  end

  it 'treats tags as a set' do
    expect(described_class.match?(audience(rule('tags', 'eq', 'beta_tester')), attrs)).to be true
    expect(described_class.match?(audience(rule('tags', 'eq', 'other')), attrs)).to be false
    expect(described_class.match?(audience(rule('tags', 'neq', 'other')), attrs)).to be true
    expect(described_class.match?(audience(rule('tags', 'neq', 'beta')), attrs)).to be false
    expect(described_class.match?(audience(rule('tags', 'in', ['beta_tester'])), attrs)).to be true
    expect(described_class.match?(audience(rule('tags', 'in', %w[x y])), attrs)).to be false
  end

  it 'never matches a missing attribute on eq, in, gte, lt and never raises' do
    expect(described_class.match?(audience(rule('platform', 'eq', 'ios')), {})).to be false
    expect(described_class.match?(audience(rule('locale', 'in', ['en'])), {})).to be false
    expect(described_class.match?(audience(rule('app_version', 'gte', '1.0.0')), {})).to be false
    expect(described_class.match?(audience(rule('app_version', 'lt', '1.0.0')), {})).to be false
    expect(described_class.match?(audience(rule('tags', 'eq', 'x')), {})).to be false
    expect(described_class.match?(audience(rule('platform', 'neq', 'ios')), {})).to be true
    expect(described_class.match?(audience(rule('tags', 'neq', 'x')), {})).to be true
  end

  it 'ANDs rules' do
    both = audience(rule('platform', 'eq', 'ios'), rule('locale', 'eq', 'en'))
    one_off = audience(rule('platform', 'eq', 'ios'), rule('locale', 'eq', 'fr'))
    expect(described_class.match?(both, attrs)).to be true
    expect(described_class.match?(one_off, attrs)).to be false
  end
end
