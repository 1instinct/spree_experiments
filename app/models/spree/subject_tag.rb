module Spree
  class SubjectTag < Spree::Base
    validates :subject_key, :tag, presence: true
    validates :tag, uniqueness: { scope: :subject_key }
  end
end
