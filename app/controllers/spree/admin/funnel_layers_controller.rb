module Spree
  module Admin
    class FunnelLayersController < ResourceController
      before_action :ensure_defaults, only: :index

      protected

      def collection
        super.ordered
      end

      def location_after_save
        spree.admin_funnel_layers_path
      end

      def permitted_resource_params
        attrs = %i[name position]
        attrs << :key if @funnel_layer.new_record?
        params.fetch(:funnel_layer, ActionController::Parameters.new).permit(*attrs)
      end

      private

      def ensure_defaults
        Spree::FunnelLayer.ensure_defaults! unless Spree::FunnelLayer.exists?
      end
    end
  end
end
