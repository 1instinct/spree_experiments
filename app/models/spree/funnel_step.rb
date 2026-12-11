module Spree
  class FunnelStep < Spree::Base
    ROLES = %w[opt_in value ask other].freeze

    belongs_to :funnel, class_name: 'Spree::Funnel', inverse_of: :steps
    has_many :step_items, class_name: 'Spree::FunnelStepItem', foreign_key: :funnel_step_id,
                          inverse_of: :step, dependent: :destroy
    has_many :items, through: :step_items

    validates :name, presence: true
    validates :role, inclusion: { in: ROLES }
    validates :position, numericality: { only_integer: true }

    def items_in(layer_key)
      items.select { |item| item.layer_key == layer_key }
    end
  end
end
