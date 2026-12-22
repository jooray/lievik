# frozen_string_literal: true

module Ai
  # The text a rating engine sees for an event. Shared by the chat engine
  # (Ai::RatingService) and the decision engine (Ai::DecisionRatingService) so
  # switching engines never changes *what* is judged, only *how*.
  module RatingContent
    module_function

    def prepare(event)
      parts = []

      if event.metadata["title"].present?
        parts << "Title: #{event.metadata['title']}"
      end

      parts << event.content.truncate(2000)

      if event.metadata["link"].present?
        parts << "Link: #{event.metadata['link']}"
      end

      # Include linked content summaries for additional context
      linked_context = prepare_linked_content(event)
      parts << linked_context if linked_context.present?

      cluster_context = prepare_cluster(event)
      parts << cluster_context if cluster_context.present?

      parts.join("\n\n")
    end

    # A clustered event is rated as the whole item (RateEventsJob), so the
    # judge also sees what the other members add: the note that says why the
    # episode matters, the chat message with the practical detail. Short
    # excerpts, because the rated member already carries the bulk.
    CLUSTER_MEMBERS = 4
    CLUSTER_MEMBER_CHARS = 500

    def prepare_cluster(event)
      siblings = event.cluster_siblings.first(CLUSTER_MEMBERS)
      return nil if siblings.empty?

      lines = siblings.map do |sibling|
        "- [#{sibling.source.source_type}, #{sibling.published_at.to_date.iso8601}] #{sibling.content.to_s.squish.truncate(CLUSTER_MEMBER_CHARS)}"
      end

      "The same item was also posted elsewhere (same subject, judge them together as one item):\n#{lines.join("\n")}"
    end

    def prepare_linked_content(event)
      linked_contents = event.linked_contents.fetched.limit(3)
      return nil if linked_contents.empty?

      summaries = linked_contents.filter_map do |lc|
        # Skip if there was a fetch error
        next if lc.metadata&.dig("fetch_error").present?

        # Skip if content is too short to be meaningful
        next if lc.content.to_s.length < 100

        summary = lc.metadata&.dig("summary")
        title = lc.title

        # Only include if we have meaningful title or summary
        next if title.blank? && summary.blank?

        if summary.present?
          "- #{title}: #{summary}"
        else
          "- #{title}"
        end
      end

      return nil if summaries.empty?

      "Linked content:\n#{summaries.join("\n")}"
    end
  end
end
