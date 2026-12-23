# frozen_string_literal: true

# Runs the multiplexed NIP-46 listener that serves ALL pending logins/pairings at
# once (see Nostr::Nip46Supervisor). Enqueued whenever a login or pairing session
# is created, plus a recurring safety-net (config/recurring.yml) that restarts it
# if pending sessions exist but no supervisor is running (e.g. after a deploy).
#
# A cache-based singleton lock keeps exactly one supervisor alive at a time, so a
# burst of enqueues (or an overlapping recurring tick) collapses to one runner.
class Nip46SupervisorJob < ApplicationJob
  queue_as :auth

  LOCK_KEY = "nip46-supervisor-lock"
  LOCK_TTL = 30 # seconds; renewed by the heartbeat while the supervisor runs

  def perform
    # Development without a separate worker (plain `rails server`, async
    # adapter): the job runs inside the web process, wrapped in the Rails
    # executor. A code reload waits for every executor-wrapped job to finish,
    # and this one runs for minutes, so the first request after a file change
    # hangs until the login window expires. Run the loop in a plain thread
    # instead, outside the executor, so reloading never waits for it.
    if in_process_with_reloading?
      Thread.new { supervise }
    else
      supervise
    end
  end

  def supervise
    token = SecureRandom.hex(16)
    return unless Rails.cache.write(LOCK_KEY, token, unless_exist: true, expires_in: LOCK_TTL)

    Rails.logger.info("Nip46SupervisorJob acquired lock #{token}")
    finished = Queue.new
    heartbeat = start_heartbeat(token, finished)
    begin
      Nostr::Nip46Supervisor.new.run
    ensure
      # Ask, never kill: killed in the middle of a cache query, the thread leaves
      # its MySQL connection unusable for release_lock and for the next job.
      finished << true
      heartbeat.join
      release_lock(token)
    end
  end

  # Enqueue a supervisor unless one is already running (best-effort: the job's own
  # lock is the real guard, this just avoids piling up no-op jobs).
  def self.ensure_running
    perform_later unless Rails.cache.exist?(LOCK_KEY)
  end

  private

  def in_process_with_reloading?
    Rails.application.config.enable_reloading &&
      self.class.queue_adapter.is_a?(ActiveJob::QueueAdapters::AsyncAdapter)
  end

  # Keep the singleton lock fresh while we run, and stop the supervisor promptly
  # if the lock is lost (e.g. another process took over).
  def start_heartbeat(token, finished)
    Thread.new do
      until finished.pop(timeout: LOCK_TTL / 3)
        # Rescue INSIDE the loop: a transient cache error must only skip one beat.
        # If it killed the thread the lock would expire and the minutely recurring
        # task would start a SECOND supervisor (duplicate relay connections and
        # duplicate NIP-46 requests hitting the user's signer).
        begin
          break unless Rails.cache.read(LOCK_KEY) == token
          Rails.cache.write(LOCK_KEY, token, expires_in: LOCK_TTL)
        rescue => e
          Rails.logger.warn("Nip46SupervisorJob heartbeat error: #{e.class} - #{e.message}")
        end
      end
    end
  end

  def release_lock(token)
    Rails.cache.delete(LOCK_KEY) if Rails.cache.read(LOCK_KEY) == token
  end
end
