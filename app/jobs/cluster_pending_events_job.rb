# frozen_string_literal: true

# Recurring safety net behind ProcessNewEventsJob: events that have no vector
# (Ollama was down, or they predate manual entries being embedded) and recent
# events nobody has clustered yet (the AI call failed, billing was off, or they
# predate clustering). Also what back-fills an existing account after deploy.
#
# Bounded per run, oldest first, so a large backlog drains over a few runs
# instead of queueing thousands of AI calls at once.
class ClusterPendingEventsJob < ApplicationJob
  queue_as :default

  EMBED_BATCH = 100
  CLUSTER_BATCH = 100
  # Leave brand-new events to the job that is already on its way to them.
  SETTLE_TIME = 15.minutes

  def perform
    User.find_each do |user|
      events = user.events.where(events: { created_at: ..SETTLE_TIME.ago })
      unembedded = events.where(embedding: nil).order(:id).limit(EMBED_BATCH).pluck(:id)
      unclustered = if Billing.allows?(user)
        events.where(clustered_at: nil, cluster_locked: false)
              .where(published_at: ProcessNewEventsJob::CLUSTER_MAX_AGE.ago..)
              .order(:published_at, :id).limit(CLUSTER_BATCH).pluck(:id)
      else
        []
      end

      ids = (unembedded + unclustered).uniq
      ProcessNewEventsJob.perform_later(user.id, ids, rate: "none") if ids.any?
    end
  end
end
