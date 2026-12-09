module Spree
  module Admin
    class ExperimentsController < ResourceController
      # action => [statuses it may start from, resulting status, flash message]
      TRANSITIONS = {
        start: [%w[draft paused], 'running', 'Experiment started'],
        pause: [%w[running], 'paused', 'Experiment paused'],
        finish: [%w[running paused], 'ended', 'Experiment ended']
      }.freeze

      TRANSITIONS.each do |name, (from, to, message)|
        define_method(name) do
          if from.include?(@experiment.status)
            if @experiment.update(status: to)
              flash[:success] = message
            else
              flash[:error] = @experiment.errors.full_messages.to_sentence
            end
          else
            flash[:error] = "Cannot #{name == :finish ? 'end' : name} an experiment that is #{@experiment.status}"
          end
          redirect_to spree.admin_experiment_path(@experiment)
        end
      end

      def show
        @results = SpreeExperiments::Results.for(@experiment)
      end

      protected

      def collection
        super.includes(:variants, :audience).order(created_at: :desc)
      end

      def location_after_save
        spree.admin_experiment_path(@experiment)
      end

      def permitted_resource_params
        raw = params.fetch(:experiment, ActionController::Parameters.new)
        attrs = %i[name hypothesis surface audience_id fallback_variant]
        attrs << :key if @experiment.new_record?
        permitted = raw.permit(*attrs, variants_attributes: %i[id key weight position _destroy])
        if permitted[:variants_attributes]
          permitted[:variants_attributes] = permitted[:variants_attributes].to_h.reject do |_, v|
            v[:id].blank? && v[:key].blank?
          end
        end
        permitted
      end
    end
  end
end
