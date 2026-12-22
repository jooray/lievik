# frozen_string_literal: true

class RateEventsJob < ApplicationJob
  include BillingGated

  queue_as :default

  # Rating an event costs up to 3 paid AI calls, so bulk work is bounded twice:
  #
  # * BATCH_SIZE — an explicit id list is split into chunks and enqueued as one
  #   job per chunk. Keeps the serialized job payload small (a 50k-id array is
  #   multiple MB in the queue table) and limits the blast radius of a failure
  #   to a single chunk instead of the whole batch.
  # * MAX_BULK_RATE_EVENTS — absolute cap on how many events a single user
  #   request may queue. Enforced by the callers (controllers), which tell the
  #   user how many were queued and how many were skipped.
  BATCH_SIZE = 50
  MAX_BULK_RATE_EVENTS = 2_000

  # Upper bound on how long the unrated-path lock is held if a worker dies
  # without releasing it.
  LOCK_TTL = 30.minutes

  # Enqueue rating for an explicit set of event ids, chunked into BATCH_SIZE
  # jobs. Returns the number of ids queued.
  def self.enqueue_batches(channel_id, event_ids)
    ids = Array(event_ids).compact.uniq
    return 0 if ids.empty?

    ids.each_slice(BATCH_SIZE) { |chunk| perform_later(channel_id, chunk) }
    ids.size
  end

  def perform(channel_id, event_ids = nil)
    channel = Channel.find_by(id: channel_id)
    return unless channel
    # Before the batch split and the lock, so a denied job queues nothing and
    # strands no lock.
    return if billing_denies?(channel.user, "rating #{channel.name}")

    ids = Array(event_ids).compact.uniq

    # Safety net for jobs enqueued elsewhere (or before chunking existed) with a
    # huge id array: re-split into chunks instead of processing it all here.
    if ids.size > BATCH_SIZE
      Rails.logger.info("Splitting #{ids.size} event ids into #{BATCH_SIZE}-event batches for #{channel.name}")
      self.class.enqueue_batches(channel.id, ids)
      return
    end

    # Skip if a sweep is already running (see `lock_key` for what "already
    # running" means per engine).
    #
    # This guard applies only to the "rate whatever is unrated" path — that job
    # is queued from several places and re-queues itself, so overlapping runs
    # would duplicate work. Explicit id batches are distinct chunks of one
    # user request; skipping them would silently drop events from the batch.
    #
    # The claim is an atomic cache write rather than an ActivityLog existence
    # check: check-then-act let two workers both pass the check and then race on
    # the channel_events unique index, killing one job mid-batch.
    if ids.empty?
      lock_token = SecureRandom.hex(16)
      unless claim_lock(channel, lock_token)
        Rails.logger.info("Skipping rating for #{channel.name} — a sweep is already running")
        return
      end
    end

    begin
      rate_events(channel, ids)
    ensure
      release_lock(channel, lock_token) if lock_token
    end
  end

  private

  # What counts as "already running" depends on the engine, because the two
  # engines have different units of work.
  #
  # A decision-engine job rates the primary channel *and every sibling channel
  # missing a rating for that event*, so one sweep already covers the whole
  # user. Two sweeps for different channels of the same user compute the same
  # sibling set and pay for the same requests twice: measured at exactly 2x on
  # 2026-09-20 (28 `/decisions` calls where 14 sufficed — two jobs, 7 events,
  # 2 slices each). Worker threads bound the multiple, so raising
  # JOB_CONCURRENCY would scale the waste linearly. Hence a user-scoped claim.
  #
  # The chat engine has no sibling mechanism — a job rates only its own
  # channel — so it must stay per-channel. Scoping it to the user would make
  # overlapping jobs skip channels that nothing else would ever rate.
  def lock_key(channel)
    if channel.user.decision_rating?
      "rate-events-job:user:#{channel.user_id}"
    else
      "rate-events-job:channel:#{channel.id}"
    end
  end

  def claim_lock(channel, token)
    Rails.cache.write(lock_key(channel), token, unless_exist: true, expires_in: LOCK_TTL)
  end

  def release_lock(channel, token)
    key = lock_key(channel)
    Rails.cache.delete(key) if Rails.cache.read(key) == token
  end

  def rate_events(channel, ids)
    # Get events to rate
    events = if ids.present?
      channel.user.events.where(id: ids)
    else
      # Rate unrated events for this channel
      unrated_event_ids = channel.user.sources
        .joins(:events)
        .where.not(events: { id: channel.events.select(:id) })
        .select("events.id")

      Event.where(id: unrated_event_ids).limit(50)
    end

    total_events = events.count
    return if total_events.zero?

    activity_log = ActivityLog.start_activity(
      user: channel.user,
      activity_type: "rating",
      message: "Rating #{total_events} events for #{channel.name}",
      metadata: { channel_id: channel.id, total: total_events }
    )

    Rails.logger.info("Rating #{total_events} events for channel #{channel.name} (#{channel.user.decision_rating? ? 'decision' : 'chat'} engine)")

    begin
      rated_count, cancelled = if channel.user.decision_rating?
        rate_with_decision_engine(channel, events, total_events, activity_log, explicit: ids.present?)
      else
        rate_with_chat_engine(channel, events, total_events, activity_log, explicit: ids.present?)
      end

      # A cancelled log is already in its final state — don't overwrite the
      # user's "Cancelled" with "completed", and don't chain a follow-up run.
      if cancelled
        Rails.logger.info("Stopped rating for #{channel.name} — cancelled by user")
        return
      end

      activity_log.complete!(message: "Rated #{rated_count} events for #{channel.name}")
      Rails.logger.info("Finished rating events for channel #{channel.name}")

      # Re-check: if new events arrived during rating, queue another run.
      # Only for the "unrated" path — an explicit batch is one chunk of a larger
      # user request whose other chunks are already queued; chaining from every
      # chunk would multiply the follow-up jobs by the number of chunks.
      return if ids.present?

      # Only re-queue when this run actually rated something — otherwise events
      # that consistently fail (e.g. the AI returns no content) would re-queue
      # forever, hammering the API. A run that rates zero events ends the chain.
      remaining = channel.user.sources
        .joins(:events)
        .where.not(events: { id: channel.events.select(:id) })
        .count
      if remaining > 0 && rated_count > 0
        Rails.logger.info("#{remaining} unrated events remain for #{channel.name} — queueing follow-up")
        RateEventsJob.perform_later(channel.id)
      elsif remaining > 0
        Rails.logger.warn("#{remaining} unrated events remain for #{channel.name} but none could be rated this run — not re-queueing")
      end
    rescue StandardError => e
      activity_log.fail!(message: e.message)
      raise
    ensure
      # See SourceIngestionJob: a worker interrupted mid-run (deploy, restart,
      # crash loop) unwinds without raising a StandardError, which would strand
      # this log as a permanent "running" card. Must never raise itself.
      begin
        if activity_log.persisted? && activity_log.reload.active?
          activity_log.fail!(message: "Interrupted — worker stopped mid-run")
        end
      rescue ActiveRecord::RecordNotFound, ActiveRecord::ActiveRecordError
        nil
      end
    end
  end

  # One chat completion per channel/event pair (Ai::RatingService).
  def rate_with_chat_engine(channel, events, total_events, activity_log, explicit:)
    rating_service = Ai::RatingService.new(channel, activity_log_id: activity_log.id)
    rated_count = 0

    clusters = ClusterRatings.new(explicit: explicit)

    events.find_each.with_index do |event, index|
      return [ rated_count, true ] if cancelled?(activity_log, channel, rated_count)

      plan = clusters.plan(channel, event)
      if plan.done?
        rated_count += 1
      else
        result = rating_service.rate_event(plan.event)

        unless result[:error]
          plan.rows(channel) { |member| find_or_create_channel_event(channel, member) }.each do |channel_event|
            channel_event.update!(
              relevance_score: result[:score],
              relevance_reason: result[:reason],
              rating_details: plan.details(result[:details])
            )
          end
          plan.finish(channel)

          rated_count += 1
          Rails.logger.info("Rated event #{plan.event.id} for channel '#{channel.name}': score=#{result[:score]}, reason='#{result[:reason].truncate(200)}'")
        end
      end

      report_progress(activity_log, index, total_events)
    end

    [ rated_count, false ]
  end

  # One decision request per event, carrying a question for this channel AND
  # every other channel of the user that has no rating for the event yet
  # (Ai::DecisionRatingService). The state (event content) is billed once per
  # request, so rating an event for 40 channels costs about the same as for
  # one, and the per-key request limit is spent per event rather than per
  # pair. Sibling ratings are only ever *added*, never overwritten, so an
  # explicit re-rate of this channel leaves the others alone.
  def rate_with_decision_engine(channel, events, total_events, activity_log, explicit:)
    rating_service = Ai::DecisionRatingService.new(channel.user, activity_log_id: activity_log.id)
    rated_count = 0

    clusters = ClusterRatings.new(explicit: explicit)

    events.find_each.with_index do |event, index|
      return [ rated_count, true ] if cancelled?(activity_log, channel, rated_count)

      plan = clusters.plan(channel, event)
      if plan.done?
        rated_count += 1
        report_progress(activity_log, index, total_events)
        next
      end

      target_event = plan.event
      channels = [ channel ] + sibling_channels_missing_rating(channel, target_event)
      results = rating_service.rate_event(target_event, channels)

      channels.each do |target|
        result = results[target.id]
        next if result.nil? || result[:error]

        plan.rows(target) { |member| find_or_create_channel_event(target, member) }.each do |channel_event|
          # Sibling channels are only ever filled in, never overwritten.
          next if target.id != channel.id && channel_event.relevance_score.present?

          channel_event.update!(
            relevance_score: result[:score],
            relevance_reason: result[:reason],
            rating_details: plan.details(result[:details])
          )
        end
        plan.finish(target)

        if target.id == channel.id
          rated_count += 1
          Rails.logger.info("Rated event #{target_event.id} for channel '#{channel.name}' (+#{channels.size - 1} sibling channel(s)): score=#{result[:score]}")
        end
      end

      report_progress(activity_log, index, total_events)
    end

    [ rated_count, false ]
  end

  # A cluster (EventCluster) is one item and gets one rating per channel, asked
  # about the member that channel shows, with the other members' text added
  # (Ai::RatingContent). The score is written to every member's row, so the
  # threshold, the app's sync and MCP keep working per event.
  #
  # `plan` answers, for one event of the batch, what to do:
  # * not clustered — rate the event itself;
  # * clustered, and this run already rated its cluster — nothing (done);
  # * clustered, the shown member already has a score and this is a sweep —
  #   copy that score to the members missing one, no AI call (done). This is
  #   the late duplicate: the chat message about an episode rated yesterday;
  # * otherwise — rate the shown member and write to all of them. An explicit
  #   re-rate always lands here, so "rate again" re-rates the whole item.
  class ClusterRatings
    Plan = Struct.new(:event, :cluster, :done, keyword_init: true) do
      def done? = done

      # The channel_events rows the result goes to, built by the caller's block.
      def rows(_channel)
        members = cluster ? cluster.members : [ event ]
        members.map { |member| yield member }
      end

      def details(details)
        return details unless cluster

        (details || {}).merge("cluster_id" => cluster.id, "rated_event_id" => event.id)
      end

      def finish(channel)
        cluster&.sync_channel_events!(only_channel: channel)
      end
    end

    def initialize(explicit:)
      @explicit = explicit
      @rated = Set.new
    end

    def plan(channel, event)
      cluster = event.event_cluster
      return Plan.new(event: event, cluster: nil, done: false) unless cluster

      key = [ channel.id, cluster.id ]
      return Plan.new(event: event, cluster: cluster, done: true) if @rated.include?(key)

      @rated << key
      shown = cluster.representative_for(channel) || event

      if !@explicit && ChannelEvent.where(channel: channel, event: shown).where.not(relevance_score: nil).exists?
        cluster.members.each do |member|
          ChannelEvent.find_or_create_by!(channel: channel, event: member)
        rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
          nil
        end
        cluster.sync_channel_events!(only_channel: channel)
        return Plan.new(event: shown, cluster: cluster, done: true)
      end

      Plan.new(event: shown, cluster: cluster, done: false)
    end
  end

  # Re-rating an existing pair must update it, and a concurrent run may insert
  # the pair between our lookup and our insert. `create_or_find_by!` cannot do
  # this here: ChannelEvent validates uniqueness, so an existing pair raises
  # RecordInvalid (which it does not rescue) before the unique index ever
  # gets to raise RecordNotUnique.
  def find_or_create_channel_event(channel, event)
    ChannelEvent.find_or_create_by!(channel: channel, event: event)
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    ChannelEvent.find_by!(channel: channel, event: event)
  end

  def sibling_channels_missing_rating(channel, event)
    channel.user.channels
      .where.not(id: channel.id)
      .where.not(prompt: [ nil, "" ])
      .where.not(id: ChannelEvent.where(event_id: event.id).select(:channel_id))
      .order(:id)
      .to_a
  end

  # "Cancel" in the UI only flips the flag; without this check the job kept
  # burning paid AI calls and then flipped the log back to "completed".
  def cancelled?(activity_log, channel, rated_count)
    return false if activity_log.reload.active?

    Rails.logger.info("Rating for #{channel.name} cancelled after #{rated_count} events")
    true
  end

  # Update progress every 5 events
  def report_progress(activity_log, index, total_events)
    if (index + 1) % 5 == 0 || index + 1 == total_events
      activity_log.update_progress(current: index + 1, total: total_events)
    end
  end
end
