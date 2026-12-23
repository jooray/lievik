require "rails_helper"

RSpec.describe Nip46SupervisorJob do
  # The supervisor exits after a round number of seconds, exactly when a
  # heartbeat is due, so a killed heartbeat regularly died inside a cache query.
  # In production that left the MySQL connection "in use by a terminated fiber"
  # and the lock unreleased, so the next login listener could not start.
  it "lets a running heartbeat finish and releases the lock" do
    cache = ActiveSupport::Cache::MemoryStore.new
    allow(Rails).to receive(:cache).and_return(cache)
    stub_const("#{described_class}::LOCK_TTL", 0.3)

    beating = Queue.new
    completed = false
    allow(cache).to receive(:write).and_wrap_original do |original, key, value, **options|
      next original.call(key, value, **options) if options[:unless_exist]

      beating << true
      sleep 0.3 # a slow query, and the supervisor returns in the middle of it
      original.call(key, value, **options).tap { completed = true }
    end
    supervisor = instance_double(Nostr::Nip46Supervisor)
    allow(supervisor).to receive(:run) { beating.pop(timeout: 5) }
    allow(Nostr::Nip46Supervisor).to receive(:new).and_return(supervisor)

    described_class.new.perform

    expect(completed).to be(true)
    expect(cache.read(described_class::LOCK_KEY)).to be_nil
  end
end
