# frozen_string_literal: true

# What happens to freshly saved events, in the only order that works:
#
#   embed  →  cluster  →  rate
#
# Clustering needs the vectors (Clustering::Candidates), and rating needs the
# clusters: a cluster is rated once, as one item, instead of once per member
# (RateEventsJob). So ingestion and manual entry queue this job rather than
# EmbedEventsJob and RateEventsJob side by side, as they used to — which is
# also why manual entries never got a vector at all.
#
# Each step is allowed to fail without taking the next one down. Rating is
# queued from an `ensure`, so an Ollama outage or a clustering error costs the
# grouping (ClusterPendingEventsJob picks it up later), never the ratings.
class ProcessNewEventsJob < ApplicationJob
  include BillingGated

  queue_as :default

  # One at a time per user: two runs deciding about overlapping events would
  # each start a cluster for the same pair.
  limits_concurrency to: 1, key: ->(user_id, *) { "user-#{user_id}" }, duration: 20.minutes

  # Old events are embedded but not clustered: importing a feed's ten-year
  # archive would otherwise spend one AI call per item on things that were
  # dealt with long ago.
  CLUSTER_MAX_AGE = 45.days

  RATE_MODES = %w[sweep explicit none].freeze

  # rate: "sweep"    — rate whatever is unrated in every channel (ingestion)
  #       "explicit" — rate exactly these events in every channel (manual entry)
  #       "none"     — the events are old news to the rating job (the sweeper)
  def perform(user_id, event_ids, rate: "sweep")
    user = User.find_by(id: user_id)
    return unless user

    ids = user.events.where(id: Array(event_ids)).pluck(:id)

    begin
      EmbedEventsJob.perform_now(user.events.where(id: ids, embedding: nil).pluck(:id)) if ids.any?
      cluster(user, ids) if ids.any? && !billing_denies?(user, "clustering #{ids.size} events")
    ensure
      queue_rating(user, ids, rate.to_s)
    end
  end

  private

  def cluster(user, ids)
    assigner = Clustering::Assigner.new(user)
    events = user.events
      .where(id: ids, clustered_at: nil, cluster_locked: false)
      .where(published_at: CLUSTER_MAX_AGE.ago..)
      .order(:published_at, :id)

    events.each do |event|
      assigner.call(event)
    rescue Ai::Client::ApiError => e
      # clustered_at stays NULL, so the sweeper asks again.
      Rails.logger.warn("Clustering event #{event.id} failed: #{e.message}")
    rescue StandardError => e
      Rails.logger.error("Clustering event #{event.id} crashed: #{e.class} - #{e.message}")
    end
  end

  def queue_rating(user, ids, mode)
    case mode
    when "sweep"
      user.channels.find_each { |channel| RateEventsJob.perform_later(channel.id) }
    when "explicit"
      user.channels.find_each { |channel| RateEventsJob.perform_later(channel.id, ids) } if ids.any?
    end
  end
end
