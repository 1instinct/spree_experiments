module SpreeExperiments
  # Raised when an anon ID is already linked to a different user.
  class AliasConflict < StandardError; end
end
