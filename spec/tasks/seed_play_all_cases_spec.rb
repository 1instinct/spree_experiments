require 'spec_helper'
require 'rake'

RSpec.describe 'spree_experiments:seed_play_all_cases' do
  before(:all) do
    Rake.application = Rake::Application.new
    Rake::Task.define_task(:environment)
    load File.expand_path('../../lib/tasks/spree_experiments.rake', __dir__)
  end

  let(:task) { Rake::Task['spree_experiments:seed_play_all_cases'] }

  before { task.reenable }

  it 'creates a draft play_all_cases experiment with two variants' do
    task.invoke
    experiment = Spree::Experiment.find_by!(key: 'play_all_cases')
    expect(experiment.name).to eq 'Play all cases'
    expect(experiment.surface).to eq 'app'
    expect(experiment.status).to eq 'draft'
    expect(experiment.fallback_variant).to eq 'control'
    expect(experiment.variants.map { |v| [v.key, v.weight, v.position] })
      .to eq [['control', 50, 0], ['play_all', 50, 1]]
  end

  it 'is idempotent' do
    task.invoke
    task.reenable
    expect { task.invoke }.not_to change { [Spree::Experiment.count, Spree::ExperimentVariant.count] }
    expect(Spree::Experiment.where(key: 'play_all_cases').count).to eq 1
    expect(Spree::ExperimentVariant.count).to eq 2
  end

  it 'does not modify an existing experiment with that key' do
    existing = Spree::Experiment.create!(
      key: 'play_all_cases', name: 'Custom', surface: 'app', status: 'running', fallback_variant: 'control',
      variants: [Spree::ExperimentVariant.new(key: 'control', weight: 100, position: 0)]
    )
    task.invoke
    expect(existing.reload.status).to eq 'running'
    expect(existing.name).to eq 'Custom'
  end
end
