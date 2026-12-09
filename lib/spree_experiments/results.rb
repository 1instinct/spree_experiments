module SpreeExperiments
  # Per-variant results for an experiment. A subject's cohort is its first
  # exposure to the experiment; it converts with an event named by the
  # experiment's goal_event within goal_window_days of that first exposure.
  # Without a goal_event only subjects are counted. Variants are compared with `control` using
  # a two-sided two-proportion z-test (normal approximation).
  module Results
    CONTROL = 'control'.freeze

    SQL = <<~SQL.freeze
      SELECT a.variant_key AS variant_key,
             COUNT(*) AS subjects,
             COUNT(*) FILTER (WHERE EXISTS (
               SELECT 1 FROM spree_experiment_events g
               WHERE g.subject_key = x.subject_key
                 AND g.name = :goal
                 AND g.occurred_at >= x.first_exposure_at
                 AND g.occurred_at <= x.first_exposure_at + :window * INTERVAL '1 second'
             )) AS conversions
      FROM (
        SELECT subject_key, MIN(occurred_at) AS first_exposure_at
        FROM spree_experiment_events
        WHERE experiment_id = :experiment_id AND name = 'exposure'
        GROUP BY subject_key
      ) x
      INNER JOIN spree_assignments a
        ON a.experiment_id = :experiment_id AND a.subject_key = x.subject_key
      GROUP BY a.variant_key
    SQL

    def self.for(experiment)
      counts = experiment.goal_event.blank? ? exposure_counts(experiment) : counts_by_variant(experiment)
      rows = experiment.variants.map(&:key).map do |key|
        subjects, conversions = counts.fetch(key, [0, 0])
        { variant: key, subjects: subjects, conversions: conversions,
          rate: subjects.zero? ? 0.0 : conversions.to_f / subjects }
      end

      control = rows.find { |row| row[:variant] == CONTROL }
      rows.map { |row| row.merge(lift_vs_control: lift(row, control), p_value: p_value(row, control)) }
    end

    def self.counts_by_variant(experiment)
      sql = ActiveRecord::Base.send(
        :sanitize_sql_array,
        [SQL, { goal: experiment.goal_event, window: experiment.goal_window_days.days.to_i, experiment_id: experiment.id }]
      )
      ActiveRecord::Base.connection.select_all(sql).each_with_object({}) do |r, memo|
        memo[r['variant_key']] = [r['subjects'].to_i, r['conversions'].to_i]
      end
    end

    def self.exposure_counts(experiment)
      Spree::Assignment.where(experiment_id: experiment.id, subject_key: exposed_subjects(experiment))
                       .group(:variant_key).count
                       .transform_values { |subjects| [subjects, 0] }
    end

    def self.exposed_subjects(experiment)
      Spree::ExperimentEvent.where(experiment_id: experiment.id, name: 'exposure').select(:subject_key)
    end

    def self.lift(row, control)
      return nil if control.nil? || row.equal?(control) || control[:rate].zero?

      (row[:rate] - control[:rate]) / control[:rate]
    end

    def self.p_value(row, control)
      return nil if control.nil? || row.equal?(control)
      return nil if row[:subjects].zero? || control[:subjects].zero?

      n1 = control[:subjects]
      n2 = row[:subjects]
      pooled = (control[:conversions] + row[:conversions]).to_f / (n1 + n2)
      se = Math.sqrt(pooled * (1 - pooled) * (1.0 / n1 + 1.0 / n2))
      return 1.0 if se.zero?

      z = (row[:rate] - control[:rate]) / se
      Math.erfc(z.abs / Math.sqrt(2))
    end

    private_class_method :counts_by_variant, :exposure_counts, :exposed_subjects, :lift, :p_value
  end
end
