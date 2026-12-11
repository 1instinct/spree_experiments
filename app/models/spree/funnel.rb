module Spree
  # An ordered set of steps. A funnel can only be published while it passes
  # SpreeExperiments::FunnelPublishCheck (opt-in, then value, then a clear ask).
  class Funnel < Spree::Base
    STATUSES = %w[draft published].freeze
    KEY_FORMAT = /\A[a-z][a-z0-9_]*\z/.freeze

    has_many :steps, -> { order(:position, :id) },
             class_name: 'Spree::FunnelStep', inverse_of: :funnel, dependent: :destroy

    accepts_nested_attributes_for :steps, allow_destroy: true

    validates :key, presence: true, uniqueness: true, format: { with: KEY_FORMAT }
    validates :name, presence: true
    validates :status, inclusion: { in: STATUSES }
    validate :passes_publish_check, if: :published?

    def published?
      status == 'published'
    end

    def publish_check
      SpreeExperiments::FunnelPublishCheck.new(self)
    end

    # Returns false and leaves the funnel a draft when the check fails.
    def publish
      return true if update(status: 'published', published_at: Time.current)

      restore_attributes(%w[status published_at])
      false
    end

    def unpublish
      update(status: 'draft', published_at: nil)
    end

    private

    def passes_publish_check
      publish_check.failures.each do |result|
        errors.add(:base, "#{result.label}: #{result.message}")
      end
    end
  end
end
