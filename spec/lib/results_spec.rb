require 'spec_helper'

RSpec.describe SpreeExperiments::Results do
  let(:experiment) do
    Spree::Experiment.create!(
      key: 'exp', name: 'Exp', surface: 'app', status: 'running', goal_event: 'purchase',
      variants_attributes: [{ key: 'control', weight: 50, position: 0 },
                            { key: 'treatment', weight: 50, position: 1 }]
    )
  end
  let(:t0) { Time.utc(2026, 1, 1, 12) }

  def subject_in(variant, index, exposed_at: t0, judged: [])
    key = "#{variant}-#{index}"
    Spree::Assignment.create!(experiment: experiment, subject_key: key, variant_key: variant)
    Spree::ExperimentEvent.create!(experiment: experiment, subject_key: key, name: 'exposure', occurred_at: exposed_at)
    judged.each do |at|
      Spree::ExperimentEvent.create!(subject_key: key, name: 'purchase', occurred_at: at)
    end
    key
  end

  def populate(variant, subjects, conversions)
    subjects.times { |i| subject_in(variant, i, judged: i < conversions ? [t0 + 1.hour] : []) }
  end

  def row(rows, variant)
    rows.find { |r| r[:variant] == variant }
  end

  it 'computes rates, lift and a significant p-value for 100/100 subjects with 10 vs 20 conversions' do
    populate('control', 100, 10)
    populate('treatment', 100, 20)
    rows = described_class.for(experiment)

    expect(rows.map { |r| r[:variant] }).to eq %w[control treatment]
    control = row(rows, 'control')
    treatment = row(rows, 'treatment')
    expect(control).to include(subjects: 100, conversions: 10, rate: 0.1, lift_vs_control: nil, p_value: nil)
    expect(treatment).to include(subjects: 100, conversions: 20, rate: 0.2)
    expect(treatment[:lift_vs_control]).to be_within(1e-9).of(1.0)
    expect(treatment[:p_value]).to be < 0.05
  end

  it 'returns zeros and nil p-values without dividing by zero when nobody was exposed' do
    rows = described_class.for(experiment)
    expect(rows).to eq [
      { variant: 'control', subjects: 0, conversions: 0, rate: 0.0, lift_vs_control: nil, p_value: nil },
      { variant: 'treatment', subjects: 0, conversions: 0, rate: 0.0, lift_vs_control: nil, p_value: nil }
    ]
  end

  it 'handles a zero-exposure treatment next to an exposed control' do
    populate('control', 10, 2)
    treatment = row(described_class.for(experiment), 'treatment')
    expect(treatment).to include(subjects: 0, rate: 0.0, p_value: nil)
  end

  it 'gives nil lift when the control rate is zero' do
    populate('control', 10, 0)
    populate('treatment', 10, 3)
    treatment = row(described_class.for(experiment), 'treatment')
    expect(treatment[:lift_vs_control]).to be_nil
    expect(treatment[:p_value]).to be_a(Float)
  end

  it 'counts a subject once even with duplicate exposure events' do
    key = subject_in('control', 0)
    Spree::ExperimentEvent.create!(experiment: experiment, subject_key: key, name: 'exposure', occurred_at: t0 + 2.days)
    Spree::ExperimentEvent.create!(experiment: experiment, subject_key: key, name: 'exposure', occurred_at: t0 + 1.hour)
    expect(row(described_class.for(experiment), 'control')).to include(subjects: 1, conversions: 0)
  end

  it 'counts a subject once as a conversion with many purchase events' do
    subject_in('control', 0, judged: [t0 + 1.hour, t0 + 2.hours, t0 + 3.hours])
    expect(row(described_class.for(experiment), 'control')).to include(subjects: 1, conversions: 1)
  end

  it 'measures the window from the first exposure' do
    subject_in('control', 0, judged: [t0 + 7.days - 1.minute])
    subject_in('control', 1, judged: [t0 + 7.days + 1.minute])
    subject_in('control', 2, judged: [t0 - 1.minute])
    expect(row(described_class.for(experiment), 'control')).to include(subjects: 3, conversions: 1)
  end

  it 'uses the first exposure when later duplicates would widen the window' do
    key = subject_in('control', 0, judged: [t0 + 8.days])
    Spree::ExperimentEvent.create!(experiment: experiment, subject_key: key, name: 'exposure', occurred_at: t0 + 3.days)
    expect(row(described_class.for(experiment), 'control')).to include(conversions: 0)
  end

  it 'ignores purchase from other subjects and exposures of other experiments' do
    other = Spree::Experiment.create!(
      key: 'other', name: 'Other', surface: 'app', status: 'running',
      variants_attributes: [{ key: 'control', weight: 100, position: 0 }]
    )
    subject_in('control', 0)
    Spree::ExperimentEvent.create!(subject_key: 'stranger', name: 'purchase', occurred_at: t0 + 1.hour)
    Spree::ExperimentEvent.create!(experiment: other, subject_key: 'control-0', name: 'exposure', occurred_at: t0)
    expect(row(described_class.for(experiment), 'control')).to include(subjects: 1, conversions: 0)
  end

  it 'ignores events that are not purchase' do
    key = subject_in('control', 0)
    Spree::ExperimentEvent.create!(subject_key: key, name: 'other_event', occurred_at: t0 + 1.hour)
    expect(row(described_class.for(experiment), 'control')).to include(conversions: 0)
  end

  it 'uses the experiment goal_event and goal_window_days' do
    experiment.update!(goal_event: 'signup', goal_window_days: 1)
    key = subject_in('control', 0)
    Spree::ExperimentEvent.create!(subject_key: key, name: 'signup', occurred_at: t0 + 23.hours)
    late = subject_in('control', 1)
    Spree::ExperimentEvent.create!(subject_key: late, name: 'signup', occurred_at: t0 + 25.hours)
    subject_in('control', 2, judged: [t0 + 1.hour])
    expect(row(described_class.for(experiment), 'control')).to include(subjects: 3, conversions: 1)
  end

  it 'counts exposed subjects only when no goal_event is set' do
    experiment.update!(goal_event: nil)
    subject_in('control', 0, judged: [t0 + 1.hour])
    subject_in('treatment', 0)
    Spree::Assignment.create!(experiment: experiment, subject_key: 'never-exposed', variant_key: 'control')
    rows = described_class.for(experiment)
    expect(row(rows, 'control')).to include(subjects: 1, conversions: 0, p_value: nil)
    expect(row(rows, 'treatment')).to include(subjects: 1, conversions: 0)
  end
end
