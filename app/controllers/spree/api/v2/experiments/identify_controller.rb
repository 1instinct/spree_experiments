module Spree
  module Api
    module V2
      module Experiments
        class IdentifyController < Experiments::BaseController
          def create
            return render_error_payload('invalid or missing access token', 401) unless token_user

            SpreeExperiments::SubjectResolver.identify!(anon_id: anon_id, user: token_user)
            head :no_content
          rescue SpreeExperiments::AliasConflict, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique => e
            render_error_payload(e.message, 409)
          end
        end
      end
    end
  end
end
