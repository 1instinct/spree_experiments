module Spree
  module Api
    module V2
      module Experiments
        class EventsController < Experiments::BaseController
          MAX_EVENTS = 100
          MAX_NAME_LENGTH = 64
          MAX_PROPERTIES_BYTES = 8 * 1024
          MAX_PAST = 7.days
          MAX_FUTURE = 5.minutes

          def create
            events = params.permit(events: [:name, :experiment_key, :occurred_at, { properties: {} }])[:events]
            return render_error_payload('events must be an array', 400) unless events.is_a?(Array)
            return render_error_payload("at most #{MAX_EVENTS} events per request", 413) if events.size > MAX_EVENTS
            if events.any? { |event| event[:name].to_s.length > MAX_NAME_LENGTH }
              return render_error_payload("event name is longer than #{MAX_NAME_LENGTH} characters", 400)
            end
            if events.any? { |event| event[:properties].to_h.to_json.bytesize > MAX_PROPERTIES_BYTES }
              return render_error_payload("event properties exceed #{MAX_PROPERTIES_BYTES} bytes of JSON", 413)
            end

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

          # Client clocks are untrusted: clamp to [now - 7 days, now + 5 minutes] so a bad
          # clock cannot move an event outside the results window.
          def parse_time(value)
            now = Time.current
            Time.iso8601(value.to_s).clamp(now - MAX_PAST, now + MAX_FUTURE)
          end
        end
      end
    end
  end
end
