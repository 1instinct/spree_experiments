module Spree
  class ExperimentVariant < Spree::Base
    belongs_to :experiment, class_name: 'Spree::Experiment', inverse_of: :variants

    validates :key, presence: true, format: { with: Spree::Experiment::KEY_FORMAT },
                    uniqueness: { scope: :experiment_id }
    validates :weight, numericality: { only_integer: true }
    validate :key_unchanged_after_draft, on: :update

    private

    # Assignments store the variant key, so renaming a variant once subjects may
    # hold it would silently move them to a key that no longer exists.
    def key_unchanged_after_draft
      return unless will_save_change_to_key? && experiment && experiment.status_in_database != 'draft'

      errors.add(:key, 'cannot be renamed once the experiment has left draft')
    end
  end
end
