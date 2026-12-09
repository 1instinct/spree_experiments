module Spree
  class ExperimentVariant < Spree::Base
    belongs_to :experiment, class_name: 'Spree::Experiment', inverse_of: :variants

    validates :key, presence: true, format: { with: Spree::Experiment::KEY_FORMAT },
                    uniqueness: { scope: :experiment_id }
    validates :weight, numericality: { only_integer: true }
  end
end
