module SpreeExperiments
  class Engine < ::Rails::Engine
    require 'spree/core'

    isolate_namespace Spree
    engine_name 'spree_experiments'

    config.autoload_paths += Dir["#{config.root}/lib"]
    config.generators { |gen| gen.test_framework :rspec }

    def self.activate
      Dir[File.join(__dir__, '../../app/**/*_decorator*.rb')].each do |klass|
        Rails.application.config.cache_classes ? require(klass) : load(klass)
      end
    end

    config.to_prepare(&method(:activate).to_proc)

    initializer 'spree_experiments.register_ability' do
      require 'spree_experiments/ability'
      Spree::Ability.register_ability(SpreeExperiments::Ability)
    end
  end
end
