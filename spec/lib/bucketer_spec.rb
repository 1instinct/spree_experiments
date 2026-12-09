require 'spec_helper'
require 'securerandom'

RSpec.describe SpreeExperiments::Bucketer do
  def experiment(*weights)
    variants = weights.each_with_index.map do |w, i|
      Spree::ExperimentVariant.new(key: "v#{i}", weight: w, position: i)
    end
    Spree::Experiment.new(key: 'exp', variants: variants)
  end

  it 'is deterministic' do
    exp = experiment(50, 50)
    first = described_class.variant_for(exp, 'user-1')
    20.times { expect(described_class.variant_for(exp, 'user-1')).to eq first }
  end

  it 'splits a 50/50 experiment within 48 to 52 percent' do
    exp = experiment(50, 50)
    counts = Hash.new(0)
    10_000.times { counts[described_class.variant_for(exp, SecureRandom.uuid)] += 1 }
    %w[v0 v1].each { |k| expect(counts[k]).to be_between(4800, 5200) }
  end

  it 'falls back to the last variant when weights sum below 100' do
    exp = experiment(0, 0)
    expect(described_class.variant_for(exp, 'anyone')).to eq 'v1'
  end

  it 'returns nil with no variants' do
    expect(described_class.variant_for(experiment, 'anyone')).to be_nil
  end
end
