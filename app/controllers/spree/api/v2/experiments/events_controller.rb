module Spree
  module Api
    module V2
      module Experiments
        class EventsController < Experiments::BaseController
          MAX_EVENTS = 100

          def create
            events = params.permit(events: [:name, :experiment_key, :occurred_at, { properties: {} }])[:events]
            return render_error_payload('events must be an array', 400) unless events.is_a?(Array)
            return render_error_payload("at most #{MAX_EVENTS} events per request", 413) if events.size > MAX_EVENTS

            Spree::ExperimentEvent.transaction { events.each { |event| store(event) } }
            head :accepted
          rescue ActiveRecord::RecordInvalid, ArgumentError => e
            render_error_payload(e.message, 400)
          end

          private

          def store(event)
            experiment_id = experiment_ids[event[:experiment_key]]
            return if event[:name] == 'exposure' && exposed?(experiment_id)

            Spree::ExperimentEvent.create!(
              experiment_id: experiment_id, subject_key: subject_key, name: event[:name],
              properties: event[:properties].to_h, occurred_at: parse_time(event[:occurred_at])
            )
          end

          # One exposure per subject and experiment. Check-then-insert, so two truly
          # concurrent first exposures may both land; analysis should count distinct subjects.
          def exposed?(experiment_id)
            Spree::ExperimentEvent.exists?(experiment_id: experiment_id, subject_key: subject_key, name: 'exposure')
          end

          def experiment_ids
            @experiment_ids ||= Hash.new { |hash, key| hash[key] = Spree::Experiment.where(key: key).pick(:id) }
          end

          def subject_key
            @subject_key ||= super
          end

          def parse_time(value)
            Time.iso8601(value.to_s)
          end
        end
      end
    end
  end
end
