require 'spec_helper'

RSpec.describe Spree::Admin::ExperimentsController, type: :controller do
  routes { Spree::Core::Engine.routes }
  render_views

  let(:admin) do
    Spree::LegacyUser.create!.tap do |user|
      user.spree_roles << Spree::Role.find_or_create_by!(name: 'admin')
    end
  end
  let(:plain_user) { Spree::LegacyUser.create! }

  def spree
    Spree::Core::Engine.routes.url_helpers
  end

  def sign_in(user)
    allow(controller).to receive(:try_spree_current_user).and_return(user)
  end

  def create_experiment(attrs = {})
    Spree::Experiment.create!({
      key: 'play_all', name: 'Play all', surface: 'app', status: 'draft',
      variants_attributes: [{ key: 'control', weight: 50, position: 0 },
                            { key: 'treatment', weight: 50, position: 1 }]
    }.merge(attrs))
  end

  context 'as a non-admin user' do
    before { sign_in(plain_user) }

    it 'is sent to the forbidden page, which responds 403' do
      get :index
      expect(response).to redirect_to(spree.admin_forbidden_path)
    end

    it 'cannot start an experiment' do
      experiment = create_experiment
      post :start, params: { id: experiment.id }
      expect(response).to redirect_to(spree.admin_forbidden_path)
      expect(experiment.reload.status).to eq 'draft'
    end
  end

  context 'as an admin' do
    before { sign_in(admin) }

    describe 'GET index' do
      it 'lists experiments with status, surface, audience and split' do
        audience = Spree::Audience.create!(name: 'iOS users', rules: [])
        create_experiment(audience: audience)
        get :index
        expect(response).to have_http_status(:ok)
        expect(response.body).to include('Play all', 'draft', 'app', 'iOS users', 'control 50', 'treatment 50')
      end
    end

    describe 'POST create' do
      let(:params) do
        { experiment: {
          name: 'New', key: 'new_exp', hypothesis: 'Faster', surface: 'site', fallback_variant: 'control',
          variants_attributes: {
            '0' => { key: 'control', weight: '70', position: '0' },
            '1' => { key: 'treatment', weight: '30', position: '1' },
            '2' => { key: '', weight: '', position: '2' }
          }
        } }
      end

      it 'creates a draft experiment with variants, ignoring blank rows' do
        post :create, params: params
        experiment = Spree::Experiment.find_by!(key: 'new_exp')
        expect(experiment.status).to eq 'draft'
        expect(experiment.variants.map { |v| [v.key, v.weight] }).to eq [['control', 70], ['treatment', 30]]
        expect(response).to redirect_to(spree.admin_experiment_path(experiment))
      end

      it 'does not let the form set the status' do
        params[:experiment][:status] = 'running'
        post :create, params: params
        expect(Spree::Experiment.find_by!(key: 'new_exp').status).to eq 'draft'
      end

      it 're-renders the form with the validation error when weights are invalid' do
        params[:experiment][:variants_attributes]['1'][:weight] = '20'
        post :create, params: params
        expect(response).to have_http_status(:ok)
        expect(response.body).to include('weights must sum to 100')
        expect(Spree::Experiment.where(key: 'new_exp')).to be_empty
      end

      it 're-renders the form with the validation error for duplicate variant keys' do
        params[:experiment][:variants_attributes]['1'][:key] = 'control'
        post :create, params: params
        expect(response.body).to include('keys must be unique')
      end
    end

    describe 'PUT update' do
      it 'updates weights and ignores a key change' do
        experiment = create_experiment
        control, treatment = experiment.variants.to_a
        put :update, params: { id: experiment.id, experiment: {
          key: 'renamed', name: 'Renamed',
          variants_attributes: { '0' => { id: control.id, weight: '10' }, '1' => { id: treatment.id, weight: '90' } }
        } }
        experiment.reload
        expect([experiment.key, experiment.name]).to eq ['play_all', 'Renamed']
        expect(experiment.variants.map(&:weight)).to eq [10, 90]
      end
    end

    describe 'PUT update goal fields' do
      it 'saves the goal event and window' do
        experiment = create_experiment
        put :update, params: { id: experiment.id, experiment: { goal_event: 'signup', goal_window_days: '14' } }
        experiment.reload
        expect([experiment.goal_event, experiment.goal_window_days]).to eq ['signup', 14]
      end

      it 're-renders with an error for a malformed goal event' do
        experiment = create_experiment
        put :update, params: { id: experiment.id, experiment: { goal_event: 'bad name' } }
        expect(experiment.reload.goal_event).to be_nil
        expect(response.body).to include('Goal event')
      end
    end

    describe 'PUT update on a live experiment' do
      let(:experiment) { create_experiment(status: 'running') }
      let(:control) { experiment.variants.first }
      let(:treatment) { experiment.variants.last }

      it 'ignores a key on an existing variant row and keeps weights editable' do
        put :update, params: { id: experiment.id, experiment: { variants_attributes: {
          '0' => { id: control.id, key: 'renamed', weight: '20' }, '1' => { id: treatment.id, weight: '80' }
        } } }
        expect(experiment.reload.variants.map { |v| [v.key, v.weight] }).to eq [['control', 20], ['treatment', 80]]
      end

      it 'accepts a key on a new variant row' do
        put :update, params: { id: experiment.id, experiment: { variants_attributes: {
          '0' => { id: control.id, weight: '40' }, '1' => { id: treatment.id, weight: '40' },
          '2' => { key: 'third', weight: '20', position: '2' }
        } } }
        expect(experiment.reload.variants.map(&:key)).to eq %w[control treatment third]
      end

      it 'rejects removing a variant and shows the error' do
        put :update, params: { id: experiment.id, experiment: { variants_attributes: {
          '0' => { id: control.id, _destroy: '1' }, '1' => { id: treatment.id, weight: '100' }
        } } }
        expect(response).to have_http_status(:ok)
        expect(response.body).to include('cannot be removed')
        expect(experiment.reload.variants.map { |v| [v.key, v.weight] }).to eq [['control', 50], ['treatment', 50]]
      end

      it 'does not offer key editing or removal for existing variants in the form' do
        get :edit, params: { id: experiment.id }
        expect(response.body).not_to include("experiment[variants_attributes][0][_destroy]")
        expect(response.body).to match(/name="experiment\[variants_attributes\]\[0\]\[key\]"[^>]*disabled|disabled[^>]*name="experiment\[variants_attributes\]\[0\]\[key\]"/)
      end
    end

    describe 'PUT update on a draft experiment' do
      it 'allows renaming and removing variants' do
        experiment = create_experiment
        control, treatment = experiment.variants.to_a
        put :update, params: { id: experiment.id, experiment: { variants_attributes: {
          '0' => { id: control.id, key: 'base', weight: '100' }, '1' => { id: treatment.id, _destroy: '1' }
        } } }
        expect(experiment.reload.variants.map { |v| [v.key, v.weight] }).to eq [['base', 100]]
      end
    end

    describe 'GET new / edit / show' do
      it 'renders the new form with the expected fields' do
        get :new
        expect(response.body).to include('experiment[name]', 'experiment[key]', 'experiment[hypothesis]',
                                         'experiment[surface]', 'experiment[audience_id]',
                                         'experiment[fallback_variant]', 'experiment[variants_attributes][0][weight]')
      end

      it 'renders the edit form' do
        get :edit, params: { id: create_experiment.id }
        expect(response).to have_http_status(:ok)
      end

      it 'shows controls and the results table' do
        experiment = create_experiment(goal_event: 'purchase')
        Spree::Assignment.create!(experiment: experiment, subject_key: 's1', variant_key: 'control')
        Spree::ExperimentEvent.create!(experiment: experiment, subject_key: 's1', name: 'exposure', occurred_at: Time.current)
        get :show, params: { id: experiment.id }
        expect(response).to have_http_status(:ok)
        expect(response.body).to include('Start', 'Pause', 'End', 'purchase', 'Lift vs control', 'p-value')
      end

      it 'says so when no goal event is set' do
        get :show, params: { id: create_experiment.id }
        expect(response.body).to include('No goal event is set')
      end
    end

    describe 'status transitions' do
      let(:experiment) { create_experiment }

      it 'starts a draft experiment' do
        post :start, params: { id: experiment.id }
        expect(experiment.reload.status).to eq 'running'
        expect(flash[:success]).to be_present
        expect(response).to redirect_to(spree.admin_experiment_path(experiment))
      end

      it 'checks and changes the status under a row lock' do
        expect_any_instance_of(Spree::Experiment).to receive(:with_lock).and_call_original
        post :start, params: { id: experiment.id }
        expect(experiment.reload.status).to eq 'running'
      end

      it 'starts a paused experiment' do
        experiment.update!(status: 'paused')
        post :start, params: { id: experiment.id }
        expect(experiment.reload.status).to eq 'running'
      end

      it 'pauses a running experiment' do
        experiment.update!(status: 'running')
        post :pause, params: { id: experiment.id }
        expect(experiment.reload.status).to eq 'paused'
      end

      %w[running paused].each do |status|
        it "ends a #{status} experiment" do
          experiment.update!(status: status)
          post :finish, params: { id: experiment.id }
          expect(experiment.reload.status).to eq 'ended'
        end
      end

      {
        'draft' => %i[pause finish], 'running' => %i[start], 'paused' => %i[pause],
        'ended' => %i[start pause finish]
      }.each do |status, actions|
        actions.each do |action|
          it "rejects #{action} from #{status} with a flash error" do
            experiment.update!(status: status)
            post action, params: { id: experiment.id }
            expect(experiment.reload.status).to eq status
            expect(flash[:error]).to be_present
          end
        end
      end

      it 'shows the validation error and stays draft when weights are invalid' do
        experiment.variants.first.update_column(:weight, 10)
        post :start, params: { id: experiment.id }
        expect(experiment.reload.status).to eq 'draft'
        expect(flash[:error]).to include('weights must sum to 100')
        expect(response).to redirect_to(spree.admin_experiment_path(experiment))
      end
    end

    describe 'DELETE destroy' do
      it 'deletes the experiment' do
        experiment = create_experiment
        delete :destroy, params: { id: experiment.id }
        expect(Spree::Experiment.exists?(experiment.id)).to be false
      end
    end
  end
end
