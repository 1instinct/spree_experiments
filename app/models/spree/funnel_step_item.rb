module Spree
  class FunnelStepItem < Spree::Base
    belongs_to :step, class_name: 'Spree::FunnelStep', foreign_key: :funnel_step_id,
                      inverse_of: :step_items
    belongs_to :item, class_name: 'Spree::FunnelItem', foreign_key: :funnel_item_id,
                      inverse_of: :step_items
  end
end
