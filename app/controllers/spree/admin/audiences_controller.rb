module Spree
  module Admin
    class AudiencesController < ResourceController
      protected

      def location_after_save
        spree.admin_audiences_path
      end

      # Rules are edited as JSON text. Text that does not parse is kept as a
      # string so the model rejects it and the form re-renders with the error.
      def permitted_resource_params
        permitted = params.fetch(:audience, ActionController::Parameters.new).permit(:name, :rules)
        if permitted.key?(:rules)
          permitted[:rules] = parse_rules(permitted[:rules])
        end
        permitted
      end

      def parse_rules(text)
        return [] if text.blank?

        JSON.parse(text)
      rescue JSON::ParserError
        text
      end
    end
  end
end
