module Spree
  module Api
    module V2
      module Experiments
        # Shared by the public experiments endpoints. Every request needs an anon ID;
        # a bearer token is optional except where a subclass requires it.
        class BaseController < Spree::Api::V2::BaseController
          ANON_ID_HEADER = 'X-Experiments-Anon-Id'.freeze

          before_action :require_anon_id

          private

          def anon_id
            request.headers[ANON_ID_HEADER].presence
          end

          # 1..64 of [A-Za-z0-9_-]; anything else is rejected before any row is written.
          def require_anon_id
            if anon_id.nil?
              render_error_payload("#{ANON_ID_HEADER} header is required", 400)
            elsif !SpreeExperiments::SubjectResolver::ANON_ID_FORMAT.match?(anon_id)
              render_error_payload("#{ANON_ID_HEADER} must be 1 to 64 letters, digits, '-' or '_'", 400)
            end
          end

          # The user behind a valid, unexpired bearer token; nil otherwise. Unlike
          # spree_current_user this never renders a 401 for a bad token.
          def token_user
            return @token_user if defined?(@token_user)

            token = doorkeeper_token
            @token_user = token&.accessible? ? Spree.user_class.find_by(id: token.resource_owner_id) : nil
          end

          def subject_key
            SpreeExperiments::SubjectResolver.resolve(anon_id: anon_id, user: token_user)
          end
        end
      end
    end
  end
end
