# frozen_string_literal: true

module Clustering
  # Step 3 of clustering: put one event into the cluster it belongs to, start a
  # new cluster with its match, or leave it alone. Runs once per event
  # (events.clustered_at), incrementally, as events arrive.
  #
  # An event only ever joins a cluster when it is the same item as that
  # cluster's *primary*, not merely as some member. Plain "A matches B, B
  # matches C" chaining glued unrelated things together on real data: a chat
  # message announcing two apps at once matched both and merged their two
  # clusters into one of eight. For the same reason two existing clusters are
  # never merged automatically — that is a manual action (Clustering::Actions).
  class Assigner
    # Extra one-pair questions allowed per event when a second unclustered
    # match has to be checked against the primary of the cluster just created.
    MAX_FOLLOW_UPS = 3

    def initialize(user, verifier: nil)
      @user = user
      @verifier = verifier || Verifier.new(user)
    end

    # Returns the event's cluster, or nil when it stays on its own.
    def call(event)
      # A batch loads its events up front, and an earlier event of the same
      # batch may already have pulled this one into its cluster.
      event.reload
      return finish(event, event.event_cluster) if event.cluster_locked || event.event_cluster_id

      candidates = Candidates.new(@user, event).call
      return finish(event, nil) if candidates.empty?

      similarity = candidates.to_h { |candidate| [ candidate.event.id, candidate.similarity || 0 ] }
      others = with_cluster_primaries(candidates.map(&:event))
      verdicts = @verifier.call(event, others)
      same = others.select { |other| verdicts[other.id]&.same_item? }
                   .sort_by { |other| -(similarity[other.id] || 0) }

      cluster = join_existing(event, same) || start_new(event, same)
      finish(event, cluster)
    end

    private

    # A clustered candidate stands for its cluster, so its primary has to be
    # judged too. Primaries outside the candidates' date window are fine: the
    # cluster already vouches for them.
    def with_cluster_primaries(events)
      cluster_ids = events.filter_map(&:event_cluster_id).uniq
      return events if cluster_ids.empty?

      primary_ids = EventCluster.where(id: cluster_ids, user_id: @user.id).pluck(:primary_event_id).compact - events.map(&:id)
      events + Event.where(id: primary_ids, cluster_locked: false).includes(:source, :linked_contents).to_a
    end

    def join_existing(event, same)
      clustered = same.select(&:event_cluster_id)
      return nil if clustered.empty?

      clusters = EventCluster.where(id: clustered.map(&:event_cluster_id).uniq, user_id: @user.id).index_by(&:id)
      # `same` is ordered by similarity, so the first cluster whose primary
      # matched is the closest one.
      cluster = clustered.filter_map { |other| clusters[other.event_cluster_id] }
                         .find { |candidate| same.any? { |other| other.id == candidate.primary_event_id } }
      return nil unless cluster

      add(event, cluster)
      cluster.refresh!
    end

    def start_new(event, same)
      singles = same.reject(&:event_cluster_id)
      return nil if singles.empty?

      cluster = EventCluster.create!(user: @user)
      add(event, cluster)
      add(singles.first, cluster)
      # nil when the partner was claimed by someone else in the meantime: the
      # cluster dissolved again and the event stays on its own.
      return nil unless cluster.refresh!

      follow_ups = 0
      singles.drop(1).each do |other|
        primary = cluster.primary_event
        # The new event was already judged against `other`; only a different
        # primary needs another question.
        matches = primary.id == event.id || begin
          break if follow_ups >= MAX_FOLLOW_UPS

          follow_ups += 1
          @verifier.call(other, [ primary ])[primary.id]&.same_item?
        end
        next unless matches

        add(other, cluster)
        cluster.refresh!
      end

      cluster
    end

    # Only ever claims an event that is still on its own: the condition is in
    # the UPDATE, so a stale object cannot move an event out of the cluster
    # somebody else put it in.
    def add(event, cluster)
      claimed = Event.where(id: event.id, event_cluster_id: nil, cluster_locked: false)
                     .update_all(event_cluster_id: cluster.id, updated_at: Time.current)
      event.reload
      claimed == 1
    end

    def finish(event, cluster)
      event.update_columns(clustered_at: Time.current) if event.clustered_at.nil?
      cluster
    end
  end
end
