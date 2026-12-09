module Spree
  module Api
    module V2
      module Experiments
        class AssignmentsController < Experiments::BaseController
          def index
            assignments = SpreeExperiments::Assigner.assign(
              subject_key: subject_key,
              attributes: params.permit(:platform, :app_version, :locale).to_h,
              surface: params[:surface].to_s
            )
            render json: { assignments: assignments, fetched_at: Time.current.iso8601 }
          rescue ArgumentError => e
            render_error_payload(e.message, 400)
          end
        end
      end
    end
  end
end
