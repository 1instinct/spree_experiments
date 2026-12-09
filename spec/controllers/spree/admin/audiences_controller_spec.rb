require 'spec_helper'

RSpec.describe Spree::Admin::AudiencesController, type: :controller do
  routes { Spree::Core::Engine.routes }
  render_views

  let(:admin) do
    Spree::LegacyUser.create!.tap do |user|
      user.spree_roles << Spree::Role.find_or_create_by!(name: 'admin')
    end
  end
  def spree
    Spree::Core::Engine.routes.url_helpers
  end

  let(:rules_json) { '[{"attribute":"platform","op":"eq","value":"ios"}]' }

  it 'redirects a non-admin to the forbidden page' do
    allow(controller).to receive(:try_spree_current_user).and_return(Spree::LegacyUser.create!)
    get :index
    expect(response).to redirect_to(spree.admin_forbidden_path)
  end

  context 'as an admin' do
    before { allow(controller).to receive(:try_spree_current_user).and_return(admin) }

    it 'lists audiences' do
      Spree::Audience.create!(name: 'iOS users', rules: [])
      get :index
      expect(response.body).to include('iOS users')
    end

    it 'creates an audience from JSON rules' do
      post :create, params: { audience: { name: 'iOS', rules: rules_json } }
      audience = Spree::Audience.find_by!(name: 'iOS')
      expect(audience.rules).to eq [{ 'attribute' => 'platform', 'op' => 'eq', 'value' => 'ios' }]
      expect(response).to redirect_to(spree.admin_audiences_path)
    end

    it 'creates an audience with blank rules as everyone' do
      post :create, params: { audience: { name: 'Everyone', rules: '' } }
      expect(Spree::Audience.find_by!(name: 'Everyone').rules).to eq []
    end

    it 're-renders with an error for malformed JSON' do
      post :create, params: { audience: { name: 'Bad', rules: '[{' } }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Rules must be valid JSON')
      expect(Spree::Audience.where(name: 'Bad')).to be_empty
    end

    it 're-renders with the model error for an invalid rule' do
      post :create, params: { audience: { name: 'Bad', rules: '[{"attribute":"nope","op":"eq","value":1}]' } }
      expect(response.body).to include('unknown attribute')
    end

    it 'updates and deletes' do
      audience = Spree::Audience.create!(name: 'Old', rules: [])
      put :update, params: { id: audience.id, audience: { name: 'New', rules: rules_json } }
      expect(audience.reload.name).to eq 'New'
      delete :destroy, params: { id: audience.id }
      expect(Spree::Audience.exists?(audience.id)).to be false
    end

    it 'renders new and edit' do
      get :new
      expect(response).to have_http_status(:ok)
      get :edit, params: { id: Spree::Audience.create!(name: 'A', rules: []).id }
      expect(response.body).to include('audience[rules]')
    end
  end
end
