require 'spree_core'
require 'spree_api'
require 'spree_backend'
require 'deface'
require 'spree_experiments/engine'
require 'spree_experiments/audience_matcher'
require 'spree_experiments/bucketer'
require 'spree_experiments/results'
require 'spree_experiments/funnel_publish_check'

module SpreeExperiments
  # The funnel module (layers, items, funnels and the publish check) is optional.
  # Turn it on in an initializer: `SpreeExperiments.funnels_enabled = true`.
  # Experiments work the same with it off.
  mattr_accessor :funnels_enabled, default: false
end
