require 'spec_helper'

RSpec.describe Spree::Experiment, type: :model do
  def build_experiment(attrs = {}, weights = [50, 50])
    experiment = described_class.new({
      key: 'play_all_cases', name: 'Play all cases', surface: 'app', status: 'draft'
    }.merge(attrs))
    keys = %w[control play_all third]
    weights.each_with_index do |weight, i|
      experiment.variants.build(key: keys[i], weight: weight, position: i)
    end
    experiment
  end

  it 'is valid with weights summing to 100' do
    expect(build_experiment).to be_valid
  end

  it 'defaults the goal window to 7 days and the goal event to none' do
    experiment = described_class.new
    expect([experiment.goal_event, experiment.goal_window_days]).to eq [nil, 7]
  end

  it 'accepts a well-formed goal_event and treats blank as none' do
    expect(build_experiment(goal_event: 'checkout_completed')).to be_valid
    experiment = build_experiment(goal_event: '  ')
    expect(experiment).to be_valid
    expect(experiment.goal_event).to be_nil
  end

  it 'rejects a malformed goal_event' do
    expect(build_experiment(goal_event: 'has space')).not_to be_valid
    expect(build_experiment(goal_event: 'x' * 65)).not_to be_valid
  end

  it 'limits the goal window to 1 through 90 days' do
    [0, 91, -1].each { |days| expect(build_experiment(goal_window_days: days)).not_to be_valid }
    [1, 90].each { |days| expect(build_experiment(goal_window_days: days)).to be_valid }
  end

  it 'defaults fallback_variant to control' do
    expect(described_class.new.fallback_variant).to eq 'control'
  end

  it 'is invalid unless weights sum to 100' do
    experiment = build_experiment({}, [50, 40])
    expect(experiment).not_to be_valid
    expect(experiment.errors[:variants]).not_to be_empty
  end

  it 'is invalid when a weight is negative' do
    experiment = build_experiment({}, [110, -10])
    expect(experiment).not_to be_valid
    expect(experiment.errors[:variants]).not_to be_empty
  end

  it 'rejects an unknown surface' do
    expect(build_experiment(surface: 'tv')).not_to be_valid
  end

  it 'accepts each surface' do
    %w[app site both].each { |s| expect(build_experiment(surface: s)).to be_valid }
  end

  it 'rejects an unknown status' do
    expect(build_experiment(status: 'archived')).not_to be_valid
  end

  it 'accepts each status' do
    %w[draft running paused ended].each { |s| expect(build_experiment(status: s)).to be_valid }
  end

  it 'requires a snake_case key' do
    ['Play All', '1abc', 'a-b', '', 'a b'].each do |bad|
      expect(build_experiment(key: bad)).not_to be_valid, "expected #{bad.inspect} invalid"
    end
    expect(build_experiment(key: 'a1_b2')).to be_valid
  end

  it 'requires a unique key' do
    build_experiment.save!
    expect(build_experiment).not_to be_valid
  end

  it 'requires snake_case variant keys' do
    experiment = build_experiment
    experiment.variants.first.key = 'Control'
    expect(experiment).not_to be_valid
  end

  it 'orders variants by position' do
    experiment = build_experiment
    experiment.variants.first.position = 1
    experiment.variants.last.position = 0
    experiment.save!
    expect(experiment.reload.variants.map(&:key)).to eq %w[play_all control]
  end

  it 'accepts nested variant attributes' do
    experiment = described_class.create!(
      key: 'nested', name: 'Nested', surface: 'both', status: 'draft',
      variants_attributes: [{ key: 'control', weight: 100, position: 0 }]
    )
    expect(experiment.variants.count).to eq 1
  end

  it 'rejects duplicate variant keys in one submission with a validation error' do
    experiment = described_class.new(
      key: 'dupes', name: 'Dupes', surface: 'app', status: 'draft',
      variants_attributes: [{ key: 'control', weight: 50, position: 0 },
                            { key: 'control', weight: 50, position: 1 }]
    )
    expect(experiment).not_to be_valid
    expect(experiment.errors[:variants]).to include('keys must be unique')
    expect { experiment.save }.not_to raise_error
  end

  describe 'persisted variants once the experiment has left draft' do
    let(:experiment) { build_experiment.tap(&:save!) }
    let(:control) { experiment.variants.first }

    it 'allows renaming and removing variants in draft' do
      expect(experiment.update(variants_attributes: [{ id: control.id, key: 'renamed' }])).to be true
      expect(experiment.update(variants_attributes: [{ id: control.id, _destroy: '1' },
                                                     { key: 'extra', weight: 50, position: 3 }])).to be true
      expect(experiment.reload.variants.map(&:key)).to eq %w[play_all extra]
    end

    %w[running paused ended].each do |status|
      context "when #{status}" do
        before { experiment.update!(status: status) }

        it 'rejects a key change with a validation error' do
          expect(experiment.update(variants_attributes: [{ id: control.id, key: 'renamed' }])).to be false
          expect(experiment.errors.full_messages.to_sentence).to include('cannot be renamed')
          expect(control.reload.key).to eq 'control'
        end

        it 'rejects removing a variant with a validation error' do
          expect(experiment.update(variants_attributes: [{ id: control.id, _destroy: '1' },
                                                         { id: experiment.variants.last.id, weight: 100 }])).to be false
          expect(experiment.errors.full_messages.to_sentence).to include('cannot be removed')
          expect(experiment.reload.variants.count).to eq 2
        end

        it 'still allows weight changes' do
          expect(experiment.update(variants_attributes: [{ id: control.id, weight: 10 },
                                                         { id: experiment.variants.last.id, weight: 90 }])).to be true
          expect(experiment.reload.variants.map(&:weight)).to eq [10, 90]
        end
      end
    end
  end
end
