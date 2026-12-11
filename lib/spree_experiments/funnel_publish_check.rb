module SpreeExperiments
  # Structural check a funnel must pass before it can be published: an opt-in
  # step, then a value step, then a clear ask, in that order.
  #
  # It confirms the steps exist and are wired up. It does not judge whether the
  # value is good or the ask is persuasive.
  #
  # Works on in-memory steps, so it can run as a validation before anything is
  # saved. Steps need: role, position, collects_email, collects_phone,
  # consent_text, items. Items need: layer_key, published?, requires_payment,
  # price, url.
  class FunnelPublishCheck
    Result = Struct.new(:key, :label, :passed, :message, :step, keyword_init: true)

    OFFER_LAYER = 'offer'.freeze
    CONTENT_LAYER = 'content'.freeze

    def initialize(funnel)
      @funnel = funnel
    end

    def results
      @results ||= begin
        opt_in = check_opt_in
        value = check_value(opt_in)
        [opt_in, value, check_ask(opt_in, value)]
      end
    end

    def passed?
      results.all?(&:passed)
    end

    def failures
      results.reject(&:passed)
    end

    private

    def steps
      @steps ||= @funnel.steps.to_a
                        .reject { |step| step.respond_to?(:marked_for_destruction?) && step.marked_for_destruction? }
                        .each_with_index
                        .sort_by { |step, index| [step.position.to_i, index] }
                        .map(&:first)
    end

    def first_with_role(role, after: nil)
      pool = after ? steps.drop(steps.index(after) + 1) : steps
      pool.find { |step| step.role == role }
    end

    def items_in(step, layer_key)
      step.items.to_a.select { |item| item.layer_key == layer_key }
    end

    def check_opt_in
      step = first_with_role('opt_in')
      message =
        if step.nil?
          'Add a step with the opt-in role.'
        elsif !(step.collects_email || step.collects_phone)
          'The opt-in step must collect an email address or a phone number.'
        elsif step.consent_text.to_s.strip.empty?
          'The opt-in step needs consent text.'
        end
      result(:opt_in, 'Opt-in', step, message)
    end

    def check_value(opt_in)
      step = opt_in.step ? first_with_role('value', after: opt_in.step) : first_with_role('value')
      message =
        if step.nil?
          if first_with_role('value')
            'The value step must come after the opt-in step.'
          else
            'Add a step with the value role.'
          end
        elsif opt_in.step.nil?
          'The value step must come after an opt-in step.'
        else
          free = items_in(step, CONTENT_LAYER).select { |item| item.published? && !item.requires_payment }
          if free.empty?
            'The value step must deliver at least one published content item that is free to access.'
          end
        end
      result(:value, 'Value', step, message)
    end

    def check_ask(opt_in, value)
      anchor = value.step || opt_in.step
      step = anchor ? first_with_role('ask', after: anchor) : first_with_role('ask')
      message =
        if step.nil?
          if first_with_role('ask')
            'The ask step must come after the value step.'
          else
            'Add a step with the ask role.'
          end
        elsif value.step.nil?
          'The ask step must come after a value step.'
        else
          offers = items_in(step, OFFER_LAYER)
          if offers.size != 1
            "The ask step must link exactly one offer (it links #{offers.size})."
          elsif !priced_or_linked?(offers.first)
            'The offer on the ask step needs a price above zero or a booking link.'
          end
        end
      result(:ask, 'Clear ask', step, message)
    end

    def priced_or_linked?(offer)
      offer.price.to_f.positive? || !offer.url.to_s.strip.empty?
    end

    def result(key, label, step, message)
      Result.new(key: key, label: label, passed: message.nil?, message: message || 'Ready.', step: step)
    end
  end
end
