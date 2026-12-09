require 'spec_helper'

# Host apps on the classic autoloader (e.g. load_defaults 5.2) resolve a bare
# `BaseController` to Spree::Api::V2::BaseController, which has no subject_key.
# The dummy app runs Zeitwerk and cannot reproduce that, so guard the source text too.
RSpec.describe 'Experiments API controllers base class' do
  names = %w[assignments events identify]

  names.each do |name|
    klass_name = "Spree::Api::V2::Experiments::#{name.capitalize}Controller"

    it "#{klass_name} inherits from Spree::Api::V2::Experiments::BaseController" do
      expect(klass_name.constantize.superclass).to eq Spree::Api::V2::Experiments::BaseController
    end

    it "#{name}_controller.rb declares its superclass as Experiments::BaseController, never a bare BaseController" do
      path = File.expand_path("../../app/controllers/spree/api/v2/experiments/#{name}_controller.rb", __dir__)
      declaration = File.read(path)[/^\s*class \w+Controller\s*<\s*(\S+)/, 1]
      expect(declaration).to match(/\A(Spree::Api::V2::)?Experiments::BaseController\z/)
    end
  end
end
