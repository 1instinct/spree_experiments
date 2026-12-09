module Spree
  class Assignment < Spree::Base
    belongs_to :experiment, class_name: 'Spree::Experiment'

    validates :subject_key, :variant_key, presence: true
    validates :subject_key, uniqueness: { scope: :experiment_id }
  end
end
