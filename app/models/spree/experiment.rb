module Spree
  class Experiment < Spree::Base
    SURFACES = %w[app site both].freeze
    STATUSES = %w[draft running paused ended].freeze
    KEY_FORMAT = /\A[a-z][a-z0-9_]*\z/.freeze

    belongs_to :audience, class_name: 'Spree::Audience', optional: true
    has_many :variants, -> { order(:position) },
             class_name: 'Spree::ExperimentVariant', foreign_key: :experiment_id,
             inverse_of: :experiment, dependent: :destroy
    has_many :assignments, class_name: 'Spree::Assignment', foreign_key: :experiment_id,
                           dependent: :delete_all
    has_many :events, class_name: 'Spree::ExperimentEvent', foreign_key: :experiment_id,
                      dependent: :nullify

    accepts_nested_attributes_for :variants, allow_destroy: true

    validates :key, presence: true, uniqueness: true, format: { with: KEY_FORMAT }
    validates :name, presence: true
    validates :surface, inclusion: { in: SURFACES }
    validates :status, inclusion: { in: STATUSES }
    validates :fallback_variant, presence: true
    validates :goal_event, format: { with: /\A[A-Za-z][A-Za-z0-9_.:-]{0,63}\z/ }, allow_blank: true
    validates :goal_window_days, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 90 }
    before_validation { self.goal_event = goal_event.presence }
    validate :variant_weights_sum_to_100
    validate :variant_keys_are_unique
    validate :variants_kept_after_draft

    def draft_in_database?
      new_record? || status_in_database == 'draft'
    end

    private

    # Subjects may already hold a persisted variant, so it cannot be removed after draft.
    def variants_kept_after_draft
      return if draft_in_database?
      return unless variants.any? { |variant| variant.persisted? && variant.marked_for_destruction? }

      errors.add(:variants, 'cannot be removed once the experiment has left draft')
    end

    def variant_keys_are_unique
      keys = variants.reject(&:marked_for_destruction?).map(&:key).reject(&:blank?)
      errors.add(:variants, 'keys must be unique') if keys.uniq.size != keys.size
    end

    def variant_weights_sum_to_100
      live = variants.reject(&:marked_for_destruction?)
      weights = live.map { |variant| variant.weight.to_i }
      if weights.any?(&:negative?)
        errors.add(:variants, 'weights cannot be negative')
      elsif weights.sum != 100
        errors.add(:variants, 'weights must sum to 100')
      end
    end
  end
end
