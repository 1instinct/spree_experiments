module SpreeExperiments
  module AudienceMatcher
    module_function

    # A nil audience matches everyone. Rules are ANDed. Never raises on bad input.
    def match?(audience, attributes)
      return true if audience.nil?

      attributes = (attributes || {}).to_h.stringify_keys
      Array(audience.rules).all? { |rule| rule_matches?(rule.to_h.stringify_keys, attributes) }
    end

    def rule_matches?(rule, attributes)
      attribute = rule['attribute']
      actual = attributes[attribute]
      expected = rule['value']

      if actual.nil?
        return rule['op'] == 'neq'
      end

      return tag_rule_matches?(rule['op'], Array(actual), expected) if attribute == 'tags'

      case rule['op']
      when 'eq' then actual == expected
      when 'neq' then actual != expected
      when 'in' then Array(expected).include?(actual)
      when 'gte' then compare(attribute, actual, expected) { |c| c >= 0 }
      when 'lt' then compare(attribute, actual, expected) { |c| c < 0 }
      else false
      end
    end

    def tag_rule_matches?(op, tags, expected)
      case op
      when 'eq' then tags.include?(expected)
      when 'neq' then !tags.include?(expected)
      when 'in' then (tags & Array(expected)).any?
      else false
      end
    end

    def compare(attribute, actual, expected)
      cmp = if attribute == 'app_version'
              Gem::Version.new(actual.to_s) <=> Gem::Version.new(expected.to_s)
            else
              Float(actual) <=> Float(expected)
            end
      cmp.nil? ? false : yield(cmp)
    rescue ArgumentError, TypeError
      false
    end
  end
end
