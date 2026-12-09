module SpreeExperiments
  # Maps a request's anon ID (and user, when logged in) to the subject key that
  # assignments, tags and events hang off.
  module SubjectResolver
    module_function

    def resolve(anon_id:, user: nil)
      if user
        user_key(user) || anon_id
      else
        Spree::SubjectAlias.where(anon_id: anon_id).pick(:subject_key) || anon_id
      end
    end

    # Links anon_id to user and returns the user's subject key. The first anon ID
    # ever linked to a user becomes their key; later ones become aliases of it,
    # and their own assignments and tags are discarded.
    def identify!(anon_id:, user:)
      Spree::SubjectAlias.transaction do
        # Serializes concurrent first links for the same user.
        user.class.lock.find(user.id)

        existing = Spree::SubjectAlias.find_by(anon_id: anon_id)
        if existing&.user_id
          raise AliasConflict, 'anon ID is linked to a different user' unless existing.user_id == user.id

          return existing.subject_key
        end

        key = user_key(user) || anon_id
        if key != anon_id
          Spree::Assignment.where(subject_key: anon_id).delete_all
          Spree::SubjectTag.where(subject_key: anon_id).delete_all
        end

        alias_row = existing || Spree::SubjectAlias.new(anon_id: anon_id)
        alias_row.update!(subject_key: key, user_id: user.id)
        key
      end
    end

    def user_key(user)
      Spree::SubjectAlias.where(user_id: user.id).order(:id).pick(:subject_key)
    end
  end
end
