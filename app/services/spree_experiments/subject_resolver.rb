module SpreeExperiments
  # Maps a request's anon ID (and user, when logged in) to the subject key that
  # assignments, tags and events hang off.
  #
  # Shared devices: when a logged-in user sends an anon ID that is already linked
  # to a DIFFERENT user (user 2 logs in on user 1's phone), the anon ID's key
  # belongs to user 1 and must not be used. User 2 then gets their own key if
  # they have one, else a per-user key "user:<id>". The colon is outside
  # ANON_ID_FORMAT, so no client-supplied anon ID can collide with it.
  #
  # The per-user key is never written as an alias row. It counts as the user's
  # first subject (first link wins): when such a user later links their first
  # anon ID (identify!), and the per-user key already holds assignments, tags or
  # events, that key becomes the user's key and the anon ID an alias of it, so
  # the variants they saw on the shared device carry over exactly like an
  # anonymous subject's would. If it holds nothing, the anon ID becomes the key
  # as usual.
  module SubjectResolver
    ANON_ID_FORMAT = /\A[A-Za-z0-9_-]{1,64}\z/.freeze

    module_function

    def resolve(anon_id:, user: nil)
      linked = Spree::SubjectAlias.where(anon_id: anon_id).pick(:subject_key, :user_id)
      return linked&.first || anon_id unless user

      own = user_key(user)
      return own if own
      return per_user_key(user) if linked && linked.last && linked.last != user.id

      anon_id
    end

    # Links anon_id to user and returns the user's subject key. The first anon ID
    # ever linked to a user becomes their key (or their per-user key, see above);
    # later ones become aliases of it, and their own assignments and tags are discarded.
    def identify!(anon_id:, user:)
      Spree::SubjectAlias.transaction do
        # Serializes concurrent first links for the same user.
        user.class.lock.find(user.id)

        existing = Spree::SubjectAlias.find_by(anon_id: anon_id)
        if existing&.user_id
          raise AliasConflict, 'anon ID is linked to a different user' unless existing.user_id == user.id

          existing.subject_key
        else
          link(existing, anon_id, user)
        end
      end
    end

    def link(existing, anon_id, user)
      key = user_key(user) || (per_user_key_used?(user) ? per_user_key(user) : anon_id)
      if key != anon_id
        Spree::Assignment.where(subject_key: anon_id).delete_all
        Spree::SubjectTag.where(subject_key: anon_id).delete_all
      end

      alias_row = existing || Spree::SubjectAlias.new(anon_id: anon_id)
      alias_row.update!(subject_key: key, user_id: user.id)
      key
    end

    def user_key(user)
      Spree::SubjectAlias.where(user_id: user.id).order(:id).pick(:subject_key)
    end

    def per_user_key(user)
      "user:#{user.id}"
    end

    def per_user_key_used?(user)
      key = per_user_key(user)
      [Spree::Assignment, Spree::SubjectTag, Spree::ExperimentEvent].any? { |model| model.exists?(subject_key: key) }
    end
  end
end
