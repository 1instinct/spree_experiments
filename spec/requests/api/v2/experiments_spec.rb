require 'spec_helper'

RSpec.describe 'Experiments public API', type: :request do
  let(:anon) { 'anon-1' }
  let(:headers) { { 'X-Experiments-Anon-Id' => anon } }
  let(:user) { Spree.user_class.create! }
  let(:application) { Doorkeeper::Application.create!(name: 'test', redirect_uri: 'urn:ietf:wg:oauth:2.0:oob') }
  let(:token) { Doorkeeper::AccessToken.create!(application: application, resource_owner_id: user.id, expires_in: 3600) }
  let(:auth) { headers.merge('Authorization' => "Bearer #{token.token}") }
  let(:bad_auth) { headers.merge('Authorization' => 'Bearer nope') }
  let(:expired_auth) do
    expired = Doorkeeper::AccessToken.create!(application: application, resource_owner_id: user.id, expires_in: 1,
                                              created_at: 2.hours.ago)
    headers.merge('Authorization' => "Bearer #{expired.token}")
  end

  def experiment(key, **opts)
    Spree::Experiment.create!(
      { key: key, name: key, surface: 'app', status: 'running', fallback_variant: 'control',
        variants_attributes: [{ key: 'control', weight: 50, position: 0 },
                              { key: 'treatment', weight: 50, position: 1 }] }.merge(opts)
    )
  end

  def json
    JSON.parse(response.body)
  end

  def post_events(events, hdrs = headers)
    post '/api/v2/experiments/events', params: { events: events }.to_json,
                                       headers: hdrs.merge('CONTENT_TYPE' => 'application/json')
  end

  def event(attrs = {})
    { name: 'case_judged', occurred_at: Time.current.iso8601 }.merge(attrs)
  end

  describe 'anon ID header' do
    it 'returns 400 and creates nothing when missing' do
      experiment('exp')
      expect do
        get '/api/v2/experiments/assignments', params: { surface: 'app' }
        expect(response).to have_http_status(400)
        post_events([event], {})
        expect(response).to have_http_status(400)
        post '/api/v2/experiments/identify', headers: { 'Authorization' => "Bearer #{token.token}" }
        expect(response).to have_http_status(400)
      end.not_to(change { [Spree::Assignment.count, Spree::ExperimentEvent.count, Spree::SubjectAlias.count] })
    end

    ['a' * 65, 'has space', 'user:1', 'émoji', 'semi;colon'].each do |bad|
      it "returns 400 and creates nothing for #{bad[0, 12].inspect}" do
        experiment('exp')
        bad_headers = { 'X-Experiments-Anon-Id' => bad }
        expect do
          get '/api/v2/experiments/assignments', params: { surface: 'app' }, headers: bad_headers
          expect(response).to have_http_status(400)
          post_events([event], bad_headers)
          expect(response).to have_http_status(400)
          post '/api/v2/experiments/identify', headers: bad_headers.merge('Authorization' => "Bearer #{token.token}")
          expect(response).to have_http_status(400)
        end.not_to(change { [Spree::Assignment.count, Spree::ExperimentEvent.count, Spree::SubjectAlias.count] })
      end
    end

    it 'accepts 64 characters of letters, digits, dash and underscore' do
      experiment('exp')
      get '/api/v2/experiments/assignments', params: { surface: 'app' },
                                             headers: { 'X-Experiments-Anon-Id' => "Ab9_-#{'x' * 59}" }
      expect(response).to have_http_status(200)
    end
  end

  describe 'GET assignments' do
    it 'returns assignments and fetched_at' do
      experiment('exp')
      get '/api/v2/experiments/assignments', params: { surface: 'app', platform: 'ios' }, headers: headers
      expect(response).to have_http_status(200)
      expect(json['assignments'].keys).to eq ['exp']
      expect(%w[control treatment]).to include json['assignments']['exp']
      expect(Time.iso8601(json['fetched_at'])).to be_within(5.seconds).of(Time.current)
    end

    it 'filters by the audience attributes passed as plain params' do
      audience = Spree::Audience.create!(name: 'ios', rules: [{ 'attribute' => 'platform', 'op' => 'eq', 'value' => 'ios' }])
      experiment('exp', audience: audience)
      get '/api/v2/experiments/assignments', params: { surface: 'app', platform: 'android' }, headers: headers
      expect(json['assignments']).to eq({})
      get '/api/v2/experiments/assignments', params: { surface: 'app', platform: 'ios' }, headers: headers
      expect(json['assignments'].keys).to eq ['exp']
    end

    it 'returns 400 for an invalid or missing surface' do
      get '/api/v2/experiments/assignments', params: { surface: 'both' }, headers: headers
      expect(response).to have_http_status(400)
      get '/api/v2/experiments/assignments', headers: headers
      expect(response).to have_http_status(400)
    end

    it 'resolves through the user key with a bearer token' do
      exp = experiment('exp')
      Spree::SubjectAlias.create!(anon_id: 'first-anon', subject_key: 'first-anon', user_id: user.id)
      get '/api/v2/experiments/assignments', params: { surface: 'app' }, headers: auth
      expect(response).to have_http_status(200)
      expect(exp.assignments.pluck(:subject_key)).to eq ['first-anon']
    end

    it 'does not link the anon ID implicitly' do
      experiment('exp')
      get '/api/v2/experiments/assignments', params: { surface: 'app' }, headers: auth
      expect(Spree::SubjectAlias.where(anon_id: anon)).to be_empty
    end

    context 'on a device whose anon ID belongs to another user' do
      let(:first_user) { Spree.user_class.create! }

      before do
        SpreeExperiments::SubjectResolver.identify!(anon_id: anon, user: first_user)
        experiment('exp')
      end

      it 'gives the second user its own stable variant and stores its events under its own key' do
        own_key = "user:#{user.id}"
        get '/api/v2/experiments/assignments', params: { surface: 'app' }, headers: auth
        first = json['assignments']['exp']
        get '/api/v2/experiments/assignments', params: { surface: 'app' }, headers: auth
        expect(json['assignments']['exp']).to eq first
        expect(Spree::Assignment.find_by!(subject_key: own_key).variant_key).to eq first
        expect(Spree::Assignment.where(subject_key: anon)).to be_empty

        post_events([event(name: 'exposure', experiment_key: 'exp')], auth)
        expect(response).to have_http_status(202)
        expect(Spree::ExperimentEvent.pluck(:subject_key)).to eq [own_key]
      end

      it 'leaves the first user on its own key' do
        get '/api/v2/experiments/assignments', params: { surface: 'app' }, headers: auth
        first_token = Doorkeeper::AccessToken.create!(application: application, resource_owner_id: first_user.id,
                                                      expires_in: 3600)
        first_auth = headers.merge('Authorization' => "Bearer #{first_token.token}")
        get '/api/v2/experiments/assignments', params: { surface: 'app' }, headers: first_auth
        expect(Spree::Assignment.pluck(:subject_key)).to match_array [anon, "user:#{user.id}"]
        post_events([event], first_auth)
        expect(Spree::ExperimentEvent.last.subject_key).to eq anon
      end

      it 'keeps the second user on its variant after it identifies from another device' do
        get '/api/v2/experiments/assignments', params: { surface: 'app' }, headers: auth
        first = json['assignments']['exp']
        other_device = auth.merge('X-Experiments-Anon-Id' => 'other-device')
        post '/api/v2/experiments/identify', headers: other_device
        expect(response).to have_http_status(204)
        expect(Spree::SubjectAlias.find_by!(anon_id: 'other-device').subject_key).to eq "user:#{user.id}"
        get '/api/v2/experiments/assignments', params: { surface: 'app' }, headers: other_device
        expect(json['assignments']['exp']).to eq first
        get '/api/v2/experiments/assignments', params: { surface: 'app' },
                                               headers: { 'X-Experiments-Anon-Id' => 'other-device' }
        expect(json['assignments']['exp']).to eq first
      end
    end

    it 'treats invalid and expired tokens as anonymous' do
      exp = experiment('exp')
      [bad_auth, expired_auth].each do |hdrs|
        get '/api/v2/experiments/assignments', params: { surface: 'app' }, headers: hdrs
        expect(response).to have_http_status(200)
      end
      expect(exp.assignments.pluck(:subject_key).uniq).to eq [anon]
    end
  end

  describe 'POST identify' do
    it 'returns 401 without a token' do
      post '/api/v2/experiments/identify', headers: headers
      expect(response).to have_http_status(401)
    end

    it 'returns 401 for invalid and expired tokens' do
      [bad_auth, expired_auth].each do |hdrs|
        post '/api/v2/experiments/identify', headers: hdrs
        expect(response).to have_http_status(401)
      end
    end

    it 'links the anon ID and returns 204' do
      post '/api/v2/experiments/identify', headers: auth
      expect(response).to have_http_status(204)
      expect(Spree::SubjectAlias.find_by(anon_id: anon).user_id).to eq user.id
    end

    it 'returns 409 when the anon ID belongs to another user' do
      Spree::SubjectAlias.create!(anon_id: anon, subject_key: anon, user_id: Spree.user_class.create!.id)
      post '/api/v2/experiments/identify', headers: auth
      expect(response).to have_http_status(409)
    end

    it 'maps RecordInvalid and RecordNotUnique to 409' do
      [ActiveRecord::RecordNotUnique.new('dup'), ActiveRecord::RecordInvalid.new(Spree::SubjectAlias.new)].each do |error|
        allow(SpreeExperiments::SubjectResolver).to receive(:identify!).and_raise(error)
        post '/api/v2/experiments/identify', headers: auth
        expect(response).to have_http_status(409)
      end
    end
  end

  describe 'POST events' do
    it 'stores events for the resolved subject and returns 202' do
      exp = experiment('exp')
      post_events([event(experiment_key: 'exp', properties: { 'a' => { 'b' => 1 } })])
      expect(response).to have_http_status(202)
      stored = Spree::ExperimentEvent.last
      expect([stored.experiment_id, stored.subject_key, stored.name]).to eq [exp.id, anon, 'case_judged']
      expect(stored.properties).to eq('a' => { 'b' => 1 })
    end

    it 'stores events with a user subject key when a token is present' do
      Spree::SubjectAlias.create!(anon_id: 'first-anon', subject_key: 'first-anon', user_id: user.id)
      post_events([event], auth)
      expect(response).to have_http_status(202)
      expect(Spree::ExperimentEvent.last.subject_key).to eq 'first-anon'
    end

    it 'treats an invalid token as anonymous' do
      post_events([event], bad_auth)
      expect(response).to have_http_status(202)
      expect(Spree::ExperimentEvent.last.subject_key).to eq anon
    end

    it 'stores an unknown experiment key with nil experiment_id' do
      post_events([event(experiment_key: 'missing')])
      expect(response).to have_http_status(202)
      expect(Spree::ExperimentEvent.last.experiment_id).to be_nil
    end

    it 'deduplicates exposure events per subject and experiment' do
      a = experiment('a')
      b = experiment('b')
      post_events([event(name: 'exposure', experiment_key: 'a'), event(name: 'exposure', experiment_key: 'a'),
                   event(name: 'exposure', experiment_key: 'b')])
      post_events([event(name: 'exposure', experiment_key: 'a')])
      expect(response).to have_http_status(202)
      expect(Spree::ExperimentEvent.where(name: 'exposure').pluck(:experiment_id)).to match_array [a.id, b.id]
    end

    it 'accepts 100 events and rejects 101 with 413 storing nothing' do
      post_events(Array.new(100) { event })
      expect(response).to have_http_status(202)
      expect(Spree::ExperimentEvent.count).to eq 100
      expect { post_events(Array.new(101) { event }) }.not_to change(Spree::ExperimentEvent, :count)
      expect(response).to have_http_status(413)
    end

    it 'accepts a 64 character name and rejects a 65 character one with 400 storing nothing' do
      post_events([event(name: 'n' * 64)])
      expect(response).to have_http_status(202)
      expect { post_events([event, event(name: 'n' * 65)]) }.not_to change(Spree::ExperimentEvent, :count)
      expect(response).to have_http_status(400)
    end

    it 'rejects properties over 8 KB of JSON with 413 storing nothing' do
      post_events([event(properties: { 'p' => 'x' * 8000 })])
      expect(response).to have_http_status(202)
      expect { post_events([event, event(properties: { 'p' => 'x' * 8200 })]) }
        .not_to change(Spree::ExperimentEvent, :count)
      expect(response).to have_http_status(413)
    end

    it 'clamps occurred_at to between 7 days ago and 5 minutes ahead of server time' do
      freeze = Time.zone.parse('2026-12-08T12:00:00Z')
      allow(Time).to receive(:current).and_return(freeze)
      post_events([event(name: 'old', occurred_at: '2020-01-01T00:00:00Z'),
                   event(name: 'future', occurred_at: '2030-01-01T00:00:00Z'),
                   event(name: 'fine', occurred_at: '2026-12-07T12:00:00Z')])
      expect(response).to have_http_status(202)
      stored = Spree::ExperimentEvent.pluck(:name, :occurred_at).to_h
      expect(stored['old']).to eq freeze - 7.days
      expect(stored['future']).to eq freeze + 5.minutes
      expect(stored['fine']).to eq Time.zone.parse('2026-12-07T12:00:00Z')
    end

    it 'returns 400 and stores nothing for malformed events' do
      expect do
        post_events([event, { name: 'x', occurred_at: 'not-a-time' }])
        expect(response).to have_http_status(400)
        post_events([event, { occurred_at: Time.current.iso8601 }])
        expect(response).to have_http_status(400)
        post '/api/v2/experiments/events', params: {}.to_json, headers: headers.merge('CONTENT_TYPE' => 'application/json')
        expect(response).to have_http_status(400)
      end.not_to change(Spree::ExperimentEvent, :count)
    end
  end
end
