require 'spec_helper'
require_relative '../support_funnels'

RSpec.describe 'Admin funnels', type: :request do
  let(:admin) do
    Spree::LegacyUser.create!.tap do |user|
      user.spree_roles << Spree::Role.find_or_create_by!(name: 'admin')
    end
  end

  before do
    allow_any_instance_of(Spree::Admin::BaseController).to receive(:try_spree_current_user).and_return(admin)
  end

  around do |example|
    was = SpreeExperiments.funnels_enabled
    SpreeExperiments.funnels_enabled = true
    example.run
  ensure
    SpreeExperiments.funnels_enabled = was
  end

  it 'has no funnel routes while the module is off' do
    SpreeExperiments.funnels_enabled = false
    expect { get '/admin/funnels' }.to raise_error(ActionController::RoutingError)
  end

  it 'lists funnels and shows the menu entry' do
    build_funnel.save!
    get '/admin/funnels'
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('Guide to print pack')
  end

  it 'shows the checklist with what is missing' do
    funnel = build_funnel(ask: false)
    funnel.save!
    get "/admin/funnels/#{funnel.id}"
    expect(response.body).to include('data-check="ask" data-passed="false"')
    expect(response.body).to include('data-check="opt_in" data-passed="true"')
  end

  it 'publishes a complete funnel' do
    funnel = build_funnel
    funnel.save!
    post "/admin/funnels/#{funnel.id}/publish"
    expect(funnel.reload).to be_published
  end

  it 'does not publish an incomplete funnel' do
    funnel = build_funnel(value: false)
    funnel.save!
    post "/admin/funnels/#{funnel.id}/publish"
    expect(funnel.reload.status).to eq 'draft'
    follow_redirect!
    expect(response.body).to include('Not published')
  end

  it 'rolls back item changes when an update to a published funnel is rejected' do
    funnel = build_funnel
    funnel.save!
    funnel.publish
    ask = funnel.steps.detect { |step| step.role == 'ask' }
    patch "/admin/funnels/#{funnel.id}", params: {
      funnel: { steps_attributes: { '0' => { id: ask.id, item_ids: [''] } } }
    }
    expect(ask.reload.items.size).to eq 1
    expect(funnel.reload).to be_published
  end
end
