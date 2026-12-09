require 'spec_helper'

RSpec.describe SpreeExperiments::Engine do
  it 'is named spree_experiments' do
    expect(SpreeExperiments::Engine.engine_name).to eq 'spree_experiments'
  end
end
