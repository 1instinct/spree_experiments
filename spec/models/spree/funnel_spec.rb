require 'spec_helper'
require_relative '../../support_funnels'

RSpec.describe Spree::Funnel, type: :model do
  it 'saves an incomplete funnel as a draft' do
    funnel = build_funnel(value: false, ask: false)
    expect(funnel.save).to be true
    expect(funnel.status).to eq 'draft'
  end

  it 'publishes a funnel that passes the check' do
    funnel = build_funnel
    funnel.save!
    expect(funnel.publish).to be true
    expect(funnel.reload).to be_published
    expect(funnel.published_at).to be_present
  end

  it 'refuses to publish a funnel that fails the check and says why' do
    funnel = build_funnel(ask: false)
    funnel.save!
    expect(funnel.publish).to be false
    expect(funnel.errors.full_messages.join).to include('Clear ask')
    expect(funnel.reload.status).to eq 'draft'
  end

  it 'rejects an edit that breaks a published funnel' do
    funnel = build_funnel
    funnel.save!
    funnel.publish
    opt_in = funnel.steps.detect { |step| step.role == 'opt_in' }
    expect(funnel.update(steps_attributes: [{ id: opt_in.id, consent_text: '' }])).to be false
    expect(opt_in.reload.consent_text).to be_present
  end

  it 'can be moved back to draft' do
    funnel = build_funnel
    funnel.save!
    funnel.publish
    expect(funnel.unpublish).to be true
    expect(funnel.reload.published_at).to be_nil
  end

  it 'seeds the five default layers once and keeps renamed ones' do
    Spree::FunnelLayer.ensure_defaults!
    Spree::FunnelLayer.find_by!(key: 'copy').update!(name: 'Messaging')
    Spree::FunnelLayer.ensure_defaults!
    expect(Spree::FunnelLayer.ordered.pluck(:key)).to eq %w[offer copy content landing_page funnel]
    expect(Spree::FunnelLayer.find_by!(key: 'copy').name).to eq 'Messaging'
  end
end
