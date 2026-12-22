# frozen_string_literal: true

module ManualEvents
  class Creator
    Result = Struct.new(:event, :errors, keyword_init: true) do
      def success?
        event&.persisted? && (errors.nil? || errors.empty?)
      end
    end

    def initialize(user, content:, published_at: nil)
      @user = user
      @content = content.to_s
      @published_at = published_at || Time.current
    end

    def call
      manual_source = @user.sources.find_by(source_type: :manual)
      return Result.new(event: nil, errors: [ "No manual source configured for user" ]) unless manual_source

      event = manual_source.events.build(
        content: @content,
        published_at: @published_at,
        event_type: :original,
        external_id: SecureRandom.uuid
      )

      if event.save
        linked_contents = Links::ExtractionService.new(event).extract_and_save
        # The event is always kept and always embedded (local, free), so Ask
        # Content can find it. Summarizing its links, clustering and rating
        # are paid work: the jobs check access themselves, and Billing::Resume
        # picks the rating up once the user has it.
        if Billing.allows?(@user)
          unfetched_ids = linked_contents.select { |lc| lc.fetched_at.nil? }.map(&:id)
          FetchLinksJob.perform_later(unfetched_ids) if unfetched_ids.any?
        end
        ProcessNewEventsJob.perform_later(@user.id, [ event.id ], rate: Billing.allows?(@user) ? "explicit" : "none")

        Result.new(event: event, errors: [])
      else
        Result.new(event: event, errors: event.errors.full_messages)
      end
    end
  end
end
