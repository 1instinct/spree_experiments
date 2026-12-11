module Spree
  module Admin
    class FunnelItemsController < ResourceController
      before_action :ensure_layers, only: %i[index new edit]

      protected

      def collection
        scope = super.includes(:layer).order(:funnel_layer_id, :name)
        params[:layer].present? ? scope.joins(:layer).where(spree_funnel_layers: { key: params[:layer] }) : scope
      end

      def location_after_save
        spree.admin_funnel_items_path
      end

      # `data` is edited as JSON text. Text that does not parse is kept as a
      # string so the model rejects it and the form re-renders with the error.
      def permitted_resource_params
        permitted = params.fetch(:funnel_item, ActionController::Parameters.new)
                          .permit(:funnel_layer_id, :name, :status, :price, :url, :requires_payment, :data)
        permitted[:data] = parse_data(permitted[:data]) if permitted.key?(:data)
        permitted
      end

      private

      def ensure_layers
        Spree::FunnelLayer.ensure_defaults! unless Spree::FunnelLayer.exists?
      end

      def parse_data(text)
        return {} if text.blank?

        JSON.parse(text)
      rescue JSON::ParserError
        text
      end
    end
  end
end
