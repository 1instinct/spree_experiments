module Spree
  class SubjectAlias < Spree::Base
    validates :anon_id, :subject_key, presence: true
    validates :anon_id, uniqueness: true
  end
end
