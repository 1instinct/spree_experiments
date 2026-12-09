namespace :spree_experiments do
  desc 'Create the draft play_all_cases experiment if it does not exist (idempotent)'
  task seed_play_all_cases: :environment do
    if Spree::Experiment.exists?(key: 'play_all_cases')
      puts 'spree_experiments: play_all_cases already exists, nothing to do'
    else
      Spree::Experiment.create!(
        key: 'play_all_cases',
        name: 'Play all cases',
        surface: 'app',
        status: 'draft',
        fallback_variant: 'control',
        variants: [
          Spree::ExperimentVariant.new(key: 'control', weight: 50, position: 0),
          Spree::ExperimentVariant.new(key: 'play_all', weight: 50, position: 1)
        ]
      )
      puts 'spree_experiments: created draft experiment play_all_cases'
    end
  end
end
