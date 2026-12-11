module Spree
  module Admin
    class FunnelsController < ResourceController
      # Item links on a saved step are written as soon as they are assigned, so a
      # rejected update must be rolled back as a whole.
      around_action :roll_back_rejected_update, only: :update

      def show
        @check = @funnel.publish_check
      end

      def publish
        if @funnel.publish
          flash[:success] = 'Funnel published'
        else
          flash[:error] = "Not published. #{@funnel.errors.full_messages.to_sentence}"
        end
        redirect_to spree.admin_funnel_path(@funnel)
      end

      def unpublish
        @funnel.unpublish
        flash[:success] = 'Funnel moved back to draft'
        redirect_to spree.admin_funnel_path(@funnel)
      end

      protected

      def collection
        super.includes(:steps).order(created_at: :desc)
      end

      def location_after_save
        spree.admin_funnel_path(@funnel)
      end

      def permitted_resource_params
        raw = params.fetch(:funnel, ActionController::Parameters.new)
        attrs = %i[name]
        attrs << :key if @funnel.new_record?
        permitted = raw.permit(*attrs, steps_attributes: [
          :id, :name, :role, :position, :collects_email, :collects_phone, :consent_text, :_destroy,
          { item_ids: [] }
        ])
        if permitted[:steps_attributes]
          rows = permitted[:steps_attributes].to_h.reject { |_, step| step[:id].blank? && step[:name].blank? }
          rows.each_value { |step| step[:item_ids] = Array(step[:item_ids]).reject(&:blank?) if step.key?(:item_ids) }
          permitted[:steps_attributes] = rows
        end
        permitted
      end

      private

      def roll_back_rejected_update
        Spree::Funnel.transaction do
          yield
          raise ActiveRecord::Rollback if @funnel&.errors&.any?
        end
      end
    end
  end
end
