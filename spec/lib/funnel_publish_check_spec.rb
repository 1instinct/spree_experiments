require 'spec_helper'
require_relative '../support_funnels'

RSpec.describe SpreeExperiments::FunnelPublishCheck do
  def failed_keys(funnel)
    described_class.new(funnel).failures.map(&:key)
  end

  it 'passes with an opt-in, then value, then a single priced ask' do
    expect(described_class.new(build_funnel)).to be_passed
  end

  it 'reports all three for a funnel with no steps' do
    expect(failed_keys(build_funnel(opt_in: false, value: false, ask: false))).to eq %i[opt_in value ask]
  end

  it 'orders steps by position, not by the order they were added' do
    funnel = build_funnel(opt_in: { position: 5 }, value: { position: 6 }, ask: { position: 7 })
    funnel.steps.build(name: 'Thanks', role: 'other', position: 9)
    expect(described_class.new(funnel)).to be_passed
  end

  it 'fails value and ask when they come before the opt-in' do
    funnel = build_funnel(opt_in: { position: 2 }, value: { position: 1 }, ask: { position: 0 })
    expect(failed_keys(funnel)).to eq %i[value ask]
  end

  it 'fails the ask when it comes before the value step' do
    expect(failed_keys(build_funnel(value: { position: 2 }, ask: { position: 1 }))).to eq [:ask]
  end

  it 'needs the opt-in to collect an email or a phone number' do
    expect(failed_keys(build_funnel(opt_in: { collects_email: false }))).to eq [:opt_in]
    expect(described_class.new(build_funnel(opt_in: { collects_email: false, collects_phone: true }))).to be_passed
  end

  it 'needs consent text on the opt-in' do
    expect(failed_keys(build_funnel(opt_in: { consent_text: '  ' }))).to eq [:opt_in]
  end

  it 'needs published, free content on the value step' do
    expect(failed_keys(build_funnel(value: { items: [] }))).to eq [:value]
    expect(failed_keys(build_funnel(value: { items: [content_item(status: 'draft')] }))).to eq [:value]
    expect(failed_keys(build_funnel(value: { items: [content_item(requires_payment: true)] }))).to eq [:value]
  end

  it 'needs exactly one offer on the ask step' do
    expect(failed_keys(build_funnel(ask: { items: [] }))).to eq [:ask]
    expect(failed_keys(build_funnel(ask: { items: [offer_item, offer_item(name: 'Second')] }))).to eq [:ask]
  end

  it 'needs the offer to have a price above zero or a link' do
    expect(failed_keys(build_funnel(ask: { items: [offer_item(price: 0)] }))).to eq [:ask]
    booking = offer_item(price: nil, url: 'https://example.com/book')
    expect(described_class.new(build_funnel(ask: { items: [booking] }))).to be_passed
  end

  it 'ignores steps marked for removal' do
    funnel = build_funnel
    funnel.save!
    funnel.steps.detect { |step| step.role == 'ask' }.mark_for_destruction
    expect(failed_keys(funnel)).to eq [:ask]
  end
end
