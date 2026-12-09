require 'spec_helper'

RSpec.describe 'Admin experiments', type: :request do
  let(:admin) do
    Spree::LegacyUser.create!.tap do |user|
      user.spree_roles << Spree::Role.find_or_create_by!(name: 'admin')
    end
  end

  def sign_in(user)
    allow_any_instance_of(Spree::Admin::BaseController).to receive(:try_spree_current_user).and_return(user)
  end

  it 'answers a non-admin with 403' do
    sign_in(Spree::LegacyUser.create!)
    get '/admin/experiments'
    follow_redirect!
    expect(response).to have_http_status(:forbidden)
  end

  it 'answers a non-admin with 403 for audiences too' do
    sign_in(Spree::LegacyUser.create!)
    get '/admin/audiences'
    follow_redirect!
    expect(response).to have_http_status(:forbidden)
  end

  it 'shows an Experiments entry in the admin menu' do
    sign_in(admin)
    get '/admin/experiments'
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('id="sidebarExperiments"')
  end

  it 'lets the registered ability manage experiments and audiences for admins only' do
    expect(Spree::Ability.new(admin).can?(:manage, Spree::Experiment)).to be true
    expect(Spree::Ability.abilities).to include(SpreeExperiments::Ability)
    ability = SpreeExperiments::Ability.new(Spree::LegacyUser.new)
    expect(ability.can?(:manage, Spree::Experiment)).to be false
    expect(ability.can?(:manage, Spree::Audience)).to be false
    expect(SpreeExperiments::Ability.new(admin).can?(:manage, Spree::Audience)).to be true
  end
end
