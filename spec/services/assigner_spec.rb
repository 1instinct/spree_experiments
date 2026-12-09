require 'spec_helper'

RSpec.describe SpreeExperiments::Assigner do
  def experiment(key, status: 'running', surface: 'app', audience: nil, fallback: 'control', weights: [50, 50])
    Spree::Experiment.create!(
      key: key, name: key, surface: surface, status: status, audience: audience,
      fallback_variant: fallback,
      variants_attributes: [{ key: 'control', weight: weights[0], position: 0 },
                            { key: 'treatment', weight: weights[1], position: 1 }]
    )
  end

  def assign(subject_key = 'subject-1', surface: 'app', attributes: {})
    described_class.assign(subject_key: subject_key, attributes: attributes, surface: surface)
  end

  it 'assigns a running experiment by the bucketer and persists it' do
    exp = experiment('exp')
    expected = SpreeExperiments::Bucketer.variant_for(exp, 'subject-1')
    expect(assign).to eq('exp' => expected)
    expect(exp.assignments.pluck(:subject_key, :variant_key)).to eq [['subject-1', expected]]
  end

  it 'returns the same variant on later calls without new rows' do
    exp = experiment('exp')
    first = assign
    expect(assign).to eq first
    expect(exp.assignments.count).to eq 1
  end

  it 'does not move an existing assignment when weights of a running experiment change' do
    exp = experiment('exp', weights: [100, 0])
    expect(assign).to eq('exp' => 'control')
    exp.update!(variants_attributes: exp.variants.map { |v| { id: v.id, weight: v.key == 'control' ? 0 : 100 } })
    expect(assign).to eq('exp' => 'control')
    expect(assign('subject-2')).to eq('exp' => 'treatment')
  end

  it 'filters by surface, with both matching either' do
    experiment('app_only', surface: 'app')
    experiment('site_only', surface: 'site')
    experiment('everywhere', surface: 'both')
    expect(assign(surface: 'app').keys).to contain_exactly('app_only', 'everywhere')
    expect(assign(surface: 'site').keys).to contain_exactly('site_only', 'everywhere')
  end

  it 'omits draft experiments' do
    experiment('exp', status: 'draft')
    expect(assign).to eq({})
    expect(Spree::Assignment.count).to eq 0
  end

  it 'returns persisted assignments for a paused experiment but does not assign new subjects' do
    exp = experiment('exp')
    Spree::Assignment.create!(experiment: exp, subject_key: 'old', variant_key: 'treatment')
    exp.update!(status: 'paused')
    expect(assign('old')).to eq('exp' => 'treatment')
    expect(assign('new')).to eq({})
    expect(exp.assignments.pluck(:subject_key)).to eq ['old']
  end

  it 'returns the fallback variant for an ended experiment' do
    exp = experiment('exp', status: 'ended', fallback: 'treatment')
    Spree::Assignment.create!(experiment: exp, subject_key: 'subject-1', variant_key: 'control')
    expect(assign).to eq('exp' => 'treatment')
  end

  it "returns 'control' for an ended experiment whose fallback is not a variant key" do
    experiment('exp', status: 'ended', fallback: 'gone')
    expect(assign).to eq('exp' => 'control')
  end

  describe 'audiences' do
    let(:ios) { Spree::Audience.create!(name: 'iOS', rules: [{ attribute: 'platform', op: 'eq', value: 'ios' }]) }
    let(:lawyers) { Spree::Audience.create!(name: 'Lawyers', rules: [{ attribute: 'tags', op: 'eq', value: 'lawyer' }]) }

    it 'leaves the experiment out on an audience miss' do
      experiment('exp', audience: ios)
      expect(assign(attributes: { 'platform' => 'android' })).to eq({})
      expect(Spree::Assignment.count).to eq 0
    end

    it 'assigns on an audience hit' do
      experiment('exp', audience: ios)
      expect(assign(attributes: { platform: 'ios' }).keys).to eq ['exp']
    end

    it "matches tags from the subject's SubjectTag rows over the passed tags" do
      experiment('exp', audience: lawyers)
      expect(assign(attributes: { 'tags' => ['lawyer'] })).to eq({})
      Spree::SubjectTag.create!(subject_key: 'subject-1', tag: 'lawyer')
      expect(assign(attributes: { 'tags' => [] }).keys).to eq ['exp']
    end
  end

  describe 'when a concurrent request persists first' do
    let!(:exp) { experiment('exp') }

    # The rival's row lands after our read of persisted assignments and before our insert.
    before do
      allow(SpreeExperiments::Bucketer).to receive(:variant_for) do
        Spree::Assignment.insert_all!([{ experiment_id: exp.id, subject_key: 'subject-1', variant_key: 'treatment',
                                         created_at: Time.current, updated_at: Time.current }])
        'control'
      end
    end

    it 'returns the winning row when the uniqueness validation catches it' do
      expect(assign).to eq('exp' => 'treatment')
    end

    it 'returns the winning row when the unique index catches it' do
      allow(Spree::Assignment).to receive(:create!).and_raise(ActiveRecord::RecordNotUnique, 'duplicate key')
      expect(assign).to eq('exp' => 'treatment')
      expect(exp.assignments.pluck(:variant_key)).to eq ['treatment']
    end
  end
end
