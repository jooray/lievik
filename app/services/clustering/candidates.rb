# frozen_string_literal: true

module Clustering
  # Step 1 of clustering: which of the user's other events could be the same
  # item as this one. Cheap and deliberately generous — Clustering::Verifier
  # decides, this only keeps its prompt small.
  #
  # Three signals, all inside a window around the event's date:
  # * a shared link (the episode's URL in the feed item and in the note). This
  #   is what finds the Slovak and the English version of one post, which the
  #   embedding model puts far apart (0.56 to 0.64 on the 2026-12 sample);
  # * published within minutes of each other (see NEAR_IN_TIME);
  # * embedding similarity. On its own it is useless as a verdict: with
  #   nomic-embed-text two unrelated posts by the same author score 0.86 while
  #   the same article from Nostr and RSS scores 0.92, so there is no threshold
  #   that separates them. As a pre-filter it is fine.
  class Candidates
    Candidate = Struct.new(:event, :similarity, :shared_link, keyword_init: true)

    WINDOW = 7.days
    MIN_SIMILARITY = 0.65
    # "Posted at nearly the same moment". Translations go out together: on the
    # 2026-12 sample 9 of 11 Slovak/English pairs were under five minutes
    # apart, while by embedding the translation ranked as low as 18th among
    # the neighbours of its original.
    NEAR_IN_TIME = 45.minutes
    MAX_CANDIDATES = 10
    MAX_LINK_CANDIDATES = 4
    MAX_NEAR_CANDIDATES = 4

    def initialize(user, event)
      @user = user
      @event = event
    end

    def call
      similarities = embedding_similarities
      by_similarity = ->(ids) { ids.sort_by { |id| -(similarities[id] || 0) } }

      link_ids = shared_link_event_ids
      by_link = by_similarity.call(link_ids).first(MAX_LINK_CANDIDATES)
      by_time = by_similarity.call(near_in_time_event_ids - by_link).first(MAX_NEAR_CANDIDATES)
      by_embedding = similarities.select { |_id, score| score >= MIN_SIMILARITY }.sort_by { |_id, score| -score }.map(&:first)
      ids = (by_link + by_time + by_embedding).uniq.first(MAX_CANDIDATES)
      return [] if ids.empty?

      events = Event.where(id: ids).includes(:source, :linked_contents).index_by(&:id)
      ids.filter_map do |id|
        next unless events[id]

        Candidate.new(event: events[id], similarity: similarities[id], shared_link: link_ids.include?(id))
      end
    end

    private

    # Events detached by hand are never offered again.
    def pool
      @pool ||= @user.events
        .where.not(id: @event.id)
        .where(cluster_locked: false)
        .where(published_at: (@event.published_at - WINDOW)..(@event.published_at + WINDOW))
    end

    def shared_link_event_ids
      link_ids = @event.event_links.pluck(:linked_content_id)
      return [] if link_ids.empty?

      EventLink.where(linked_content_id: link_ids, event_id: pool.select(:id)).distinct.pluck(:event_id)
    end

    def near_in_time_event_ids
      pool.where(published_at: (@event.published_at - NEAR_IN_TIME)..(@event.published_at + NEAR_IN_TIME)).pluck(:id)
    end

    def embedding_similarities
      mine = Rag::EmbeddingService.unpack_embedding(@event.embedding)
      return {} if mine.blank?

      mine_norm = norm(mine)
      return {} if mine_norm.zero?

      pool.where.not(embedding: nil).pluck(:id, :embedding).each_with_object({}) do |(id, blob), result|
        other = Rag::EmbeddingService.unpack_embedding(blob)
        next if other.nil? || other.length != mine.length

        other_norm = norm(other)
        next if other_norm.zero?

        dot = 0.0
        mine.each_with_index { |value, index| dot += value * other[index] }
        result[id] = dot / (mine_norm * other_norm)
      end
    end

    def norm(vector)
      Math.sqrt(vector.sum { |value| value * value })
    end
  end
end
