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
          # Row lock + reload so two concurrent transitions cannot both pass the status check.
          @experiment.with_lock do
            if from.include?(@experiment.status)
              if @experiment.update(status: to)
                flash[:success] = message
              else
                flash[:error] = @experiment.errors.full_messages.to_sentence
              end
            else
              flash[:error] = "Cannot #{name == :finish ? 'end' : name} an experiment that is #{@experiment.status}"
            end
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
        attrs = %i[name hypothesis surface audience_id fallback_variant goal_event goal_window_days]
        attrs << :key if @experiment.new_record?
        permitted = raw.permit(*attrs, variants_attributes: %i[id key weight position _destroy])
        if permitted[:variants_attributes]
          rows = permitted[:variants_attributes].to_h.reject { |_, v| v[:id].blank? && v[:key].blank? }
          # Existing variants keep their key once the experiment has left draft (assignments
          # store it). Removing one is left to the model, which rejects it with an error.
          rows.each_value { |v| v.delete(:key) if v[:id].present? } unless @experiment.draft_in_database?
          permitted[:variants_attributes] = rows
        end
        permitted
      end
    end
  end
end
