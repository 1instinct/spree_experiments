module Spree
  # A reusable piece of one layer: an offer, a copy set, a content asset, a page.
  # `price`, `url` and `requires_payment` are real columns because the publish
  # check reads them. Everything else a layer needs goes in `data`.
  class FunnelItem < Spree::Base
    STATUSES = %w[draft published].freeze

    belongs_to :layer, class_name: 'Spree::FunnelLayer', foreign_key: :funnel_layer_id,
                       inverse_of: :items
    has_many :step_items, class_name: 'Spree::FunnelStepItem', foreign_key: :funnel_item_id,
                          dependent: :destroy
    has_many :steps, through: :step_items

    validates :name, presence: true
    validates :status, inclusion: { in: STATUSES }
    validates :price, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
    validates :url, format: { with: %r{\Ahttps?://\S+\z}i }, allow_blank: true
    validate :data_is_an_object

    delegate :key, to: :layer, prefix: true, allow_nil: true

    def published?
      status == 'published'
    end

    private

    def data_is_an_object
      errors.add(:data, 'must be a JSON object') unless data.is_a?(Hash)
    end
  end
end
