module Spree
  class ExperimentEvent < Spree::Base
    belongs_to :experiment, class_name: 'Spree::Experiment', optional: true

    validates :subject_key, :name, :occurred_at, presence: true
  end
end
