module SpreeExperiments
  # Returns {experiment_key => variant_key} for a subject on a surface.
  #   running: persisted assignment, else audience check, bucket and persist
  #   paused:  persisted assignment only
  #   ended:   fallback_variant ('control' if it is not a variant key)
  #   draft:   omitted
  module Assigner
    SURFACES = %w[app site].freeze
    DEFAULT_VARIANT = 'control'.freeze

    module_function

    def assign(subject_key:, attributes:, surface:)
      raise ArgumentError, "unknown surface #{surface.inspect}" unless SURFACES.include?(surface)

      experiments = Spree::Experiment.where(surface: [surface, 'both'], status: %w[running paused ended])
                                     .includes(:variants, :audience).order(:id).to_a
      persisted = Spree::Assignment.where(subject_key: subject_key, experiment_id: experiments.map(&:id))
                                   .pluck(:experiment_id, :variant_key).to_h
      attributes = (attributes || {}).to_h.stringify_keys
                                     .merge('tags' => Spree::SubjectTag.where(subject_key: subject_key).pluck(:tag))

      experiments.each_with_object({}) do |experiment, result|
        variant = case experiment.status
                  when 'running' then persisted[experiment.id] || assign_new(experiment, subject_key, attributes)
                  when 'paused' then persisted[experiment.id]
                  when 'ended' then fallback(experiment)
                  end
        result[experiment.key] = variant if variant
      end
    end

    def assign_new(experiment, subject_key, attributes)
      return unless AudienceMatcher.match?(experiment.audience, attributes)

      variant_key = Bucketer.variant_for(experiment, subject_key)
      variant_key && persist(experiment, subject_key, variant_key)
    end

    # Race-safe: if another request persisted first, its row wins.
    def persist(experiment, subject_key, variant_key)
      Spree::Assignment.transaction(requires_new: true) do
        Spree::Assignment.create!(experiment: experiment, subject_key: subject_key, variant_key: variant_key)
      end.variant_key
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid => e
      raise if e.is_a?(ActiveRecord::RecordInvalid) && !e.record.errors.of_kind?(:subject_key, :taken)

      Spree::Assignment.find_by!(experiment_id: experiment.id, subject_key: subject_key).variant_key
    end

    def fallback(experiment)
      keys = experiment.variants.map(&:key)
      keys.include?(experiment.fallback_variant) ? experiment.fallback_variant : DEFAULT_VARIANT
    end
  end
end
