require 'cancan'

module SpreeExperiments
  # Lets Spree admins manage experiments and audiences. Further roles can be
  # granted the same by adding `can :manage, Spree::Experiment` to their ability.
  class Ability
    include CanCan::Ability

    def initialize(user)
      return unless user.respond_to?(:has_spree_role?) && user.has_spree_role?('admin')

      can :manage, Spree::Experiment
      can :manage, Spree::Audience
    end
  end
end
