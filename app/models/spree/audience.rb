module Spree
  class Audience < Spree::Base
    OPS = %w[eq neq in gte lt].freeze
    ATTRIBUTES = %w[platform app_version locale tags].freeze

    has_many :experiments, class_name: 'Spree::Experiment', foreign_key: :audience_id,
                           dependent: :nullify

    validates :name, presence: true
    validate :rules_are_valid

    private

    def rules_are_valid
      unless rules.is_a?(Array)
        errors.add(:rules, rules.is_a?(String) ? 'must be valid JSON' : 'must be a list')
        return
      end

      rules.each_with_index do |rule, i|
        unless rule.is_a?(Hash)
          errors.add(:rules, "rule #{i + 1} must be an object")
          next
        end
        rule = rule.stringify_keys
        errors.add(:rules, "rule #{i + 1} has an unknown attribute") unless ATTRIBUTES.include?(rule['attribute'])
        errors.add(:rules, "rule #{i + 1} has an unknown op") unless OPS.include?(rule['op'])
        errors.add(:rules, "rule #{i + 1} needs a value") unless rule.key?('value')
      end
    end
  end
end
