# Builders shared by the funnel specs.
module FunnelSpecHelpers
  def layer(key)
    Spree::FunnelLayer.ensure_defaults!
    Spree::FunnelLayer.find_by!(key: key)
  end

  def content_item(attrs = {})
    Spree::FunnelItem.create!({ layer: layer('content'), name: 'Free guide', status: 'published' }.merge(attrs))
  end

  def offer_item(attrs = {})
    Spree::FunnelItem.create!({ layer: layer('offer'), name: 'Print pack', status: 'published', price: 19 }.merge(attrs))
  end

  # A funnel that passes the publish check. Pass overrides per step role, or
  # `false` to leave a step out.
  def build_funnel(opt_in: {}, value: {}, ask: {})
    funnel = Spree::Funnel.new(key: "funnel_#{SecureRandom.hex(4)}", name: 'Guide to print pack')
    unless opt_in == false
      funnel.steps.build({ name: 'Signup', role: 'opt_in', position: 0, collects_email: true,
                           consent_text: 'I agree to receive emails.' }.merge(opt_in))
    end
    unless value == false
      funnel.steps.build({ name: 'Guide', role: 'value', position: 1, items: [content_item] }.merge(value))
    end
    unless ask == false
      funnel.steps.build({ name: 'Offer', role: 'ask', position: 2, items: [offer_item] }.merge(ask))
    end
    funnel
  end
end

RSpec.configure { |config| config.include FunnelSpecHelpers }
