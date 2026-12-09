require 'zlib'

module SpreeExperiments
  module Bucketer
    module_function

    # Returns the key of the variant the subject falls into, or nil when the
    # experiment has no variants. Weights are cumulative in position order; if
    # they sum below 100 the last variant takes the remainder.
    def variant_for(experiment, subject_key)
      variants = experiment.variants.to_a.sort_by(&:position)
      return nil if variants.empty?

      bucket = Zlib.crc32("#{experiment.key}:#{subject_key}") % 100
      cumulative = 0
      variants.each do |variant|
        cumulative += variant.weight
        return variant.key if bucket < cumulative
      end
      variants.last.key
    end
  end
end
