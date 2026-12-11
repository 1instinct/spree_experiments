module Spree
  # A layer of the funnel stack. The five defaults are seed data: stores can
  # rename, reorder, add or remove layers. The publish check looks layers up by
  # key, so `offer` and `content` must keep their keys for it to pass.
  class FunnelLayer < Spree::Base
    DEFAULTS = [
      %w[offer Offer],
      %w[copy Copy],
      %w[content Content],
      ['landing_page', 'Landing page'],
      %w[funnel Funnel]
    ].freeze
    KEY_FORMAT = /\A[a-z][a-z0-9_]*\z/.freeze

    has_many :items, class_name: 'Spree::FunnelItem', foreign_key: :funnel_layer_id,
                     inverse_of: :layer, dependent: :restrict_with_error

    validates :key, presence: true, uniqueness: true, format: { with: KEY_FORMAT }
    validates :name, presence: true

    scope :ordered, -> { order(:position, :id) }

    # Creates any default layer that is missing. Existing layers are left as they are.
    def self.ensure_defaults!
      DEFAULTS.each_with_index do |(key, name), index|
        find_or_create_by!(key: key) do |layer|
          layer.name = name
          layer.position = index
        end
      end
    end
  end
end
