# frozen_string_literal: true

module Clustering
  # What a person can do to clusters by hand. Shared by EventClustersController
  # (web) and Api::V1::EventClustersController, so both scope ids the same way
  # and answer with the same notice.
  #
  # Every id goes through `user.events`: event ids are sequential integers, so
  # an unscoped lookup would let a caller pull another account's events into
  # their cluster and read them there.
  class Actions
    Result = Struct.new(:ok, :cluster, :message, keyword_init: true) do
      def ok? = ok
    end

    def initialize(user)
      @user = user
    end

    # "These are the same thing": the selected events *and the clusters they
    # are already in* become one cluster.
    def merge(raw_event_ids)
      ids = ChannelEvents::BulkActions.parse_event_ids(raw_event_ids).map(&:to_i).uniq
      events = @user.events.where(id: ids).to_a
      return failure("event_clusters.merge.too_few") if events.size < 2

      EventCluster.transaction do
        old_clusters = EventCluster.where(id: events.filter_map(&:event_cluster_id).uniq, user_id: @user.id).to_a
        target = old_clusters.first || EventCluster.create!(user: @user)
        member_ids = (events.map(&:id) + Event.where(event_cluster_id: old_clusters.map(&:id)).pluck(:id)).uniq
        now = Time.current

        # A merge by hand also undoes an earlier "remove" of the same event.
        Event.where(id: member_ids).update_all(event_cluster_id: target.id, cluster_locked: false, clustered_at: now, updated_at: now)
        (old_clusters - [ target ]).each { |cluster| cluster.reload.destroy! }
        accept_suggestions_between(member_ids)

        Result.new(ok: true, cluster: target.refresh!, message: I18n.t("event_clusters.merge.notice", count: member_ids.size))
      end
    end

    # Takes one event out. It is locked so the automatic pass does not put it
    # straight back, and a cluster left with a single event dissolves.
    def detach(event_id)
      event = @user.events.find_by(id: event_id)
      return failure("event_clusters.not_found") unless event&.event_cluster_id

      cluster = event.event_cluster
      now = Time.current
      event.update!(event_cluster_id: nil, cluster_locked: true)
      ChannelEvent.where(event_id: event.id, collapsed: true).update_all(collapsed: false, updated_at: now)

      Result.new(ok: true, cluster: cluster.refresh!, message: I18n.t("event_clusters.detach.notice"))
    end

    # Makes one member the item every channel shows, whatever its language.
    def set_primary(event_id)
      event = @user.events.find_by(id: event_id)
      return failure("event_clusters.not_found") unless event&.event_cluster_id

      cluster = event.event_cluster
      cluster.update!(primary_event_id: event.id, primary_locked: true)
      Result.new(ok: true, cluster: cluster.refresh!, message: I18n.t("event_clusters.set_primary.notice"))
    end

    # A "same project" suggestion the user does not want: never shown again.
    def dismiss_suggestion(similarity_id)
      similarity = EventSimilarity.where(user_id: @user.id).find_by(id: similarity_id)
      return failure("event_clusters.not_found") unless similarity

      similarity.update!(dismissed_at: Time.current)
      Result.new(ok: true, cluster: nil, message: I18n.t("event_clusters.dismiss_suggestion.notice"))
    end

    # Open suggestions for one event: level-2 pairs whose other side is not
    # already in the same cluster. Returns [[EventSimilarity, other Event], …].
    def suggestions_for(event)
      rows = EventSimilarity.where(user_id: @user.id).suggestions.involving([ event.id ]).to_a
      return [] if rows.empty?

      others = @user.events.where(id: rows.map { |row| row.counterpart_id(event.id) }).includes(:source).index_by(&:id)
      rows.filter_map do |row|
        other = others[row.counterpart_id(event.id)]
        next if other.nil? || other.cluster_locked
        next if event.event_cluster_id && other.event_cluster_id == event.event_cluster_id

        [ row, other ]
      end.sort_by { |_row, other| -other.published_at.to_i }
    end

    private

    def accept_suggestions_between(member_ids)
      EventSimilarity.where(user_id: @user.id, event_id: member_ids, other_event_id: member_ids)
                     .suggestions.update_all(dismissed_at: Time.current)
    end

    def failure(key)
      Result.new(ok: false, cluster: nil, message: I18n.t(key))
    end
  end
end
