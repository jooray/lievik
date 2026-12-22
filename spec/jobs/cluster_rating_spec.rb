# frozen_string_literal: true

require "rails_helper"

# The order is embed → cluster → rate (ProcessNewEventsJob), and a cluster is
# rated once per channel, as one item (RateEventsJob::ClusterRatings).
RSpec.describe "Clustered events in the job pipeline" do
  include ActiveJob::TestHelper

  let!(:user) { clustering_user }
  let!(:rss) { user.sources.create!(source_type: :rss, identifier: "https://example.com/feed", name: "Feed") }
  let!(:manual) { user.sources.create!(source_type: :manual, identifier: "manual", name: "Manual", distance: 1) }
  let!(:channel) { user.channels.create!(name: "News", language: "en", prompt: "criteria") }
  let!(:episode) { rss.events.create!(external_id: "ep", content: "episode with full show notes " * 4, published_at: 1.day.ago, embedding: embedding_for(0)) }
  let!(:chat) { manual.events.create!(external_id: "chat", content: "episode mentioned in chat", published_at: 1.day.ago, embedding: embedding_for(0)) }
  let!(:solo) { manual.events.create!(external_id: "solo", content: "unrelated thing", published_at: 1.day.ago, embedding: embedding_for(3)) }

  def stub_rating(score = 80)
    rated = []
    service = instance_double(Ai::RatingService)
    allow(Ai::RatingService).to receive(:new).and_return(service)
    allow(service).to receive(:rate_event) do |event|
      rated << event.id
      { score: score, reason: "ok", details: { "engine" => "chat" } }
    end
    rated
  end

  def row(event) = ChannelEvent.find_by(channel: channel, event: event)

  describe RateEventsJob do
    before { Clustering::Actions.new(user).merge([ episode.id, chat.id ]) }

    it "asks once for a cluster, about the member the channel shows, and writes to every member" do
      rated = stub_rating(80)

      described_class.perform_now(channel.id)

      expect(rated).to contain_exactly(episode.id, solo.id)
      expect(row(episode)).to have_attributes(relevance_score: 80, collapsed: false)
      expect(row(chat)).to have_attributes(relevance_score: 80, collapsed: true)
      expect(row(chat).rating_details).to include("cluster_id" => episode.reload.event_cluster_id, "rated_event_id" => episode.id)
      expect(row(solo)).to have_attributes(relevance_score: 80, collapsed: false)
    end

    it "shows the judge what the other members say" do
      expect(Ai::RatingContent.prepare(episode.reload)).to include("also posted elsewhere", "episode mentioned in chat")
      expect(Ai::RatingContent.prepare(solo)).not_to include("also posted elsewhere")
    end

    it "copies the item's score to a late duplicate without another AI call" do
      ChannelEvent.create!(channel: channel, event: episode, relevance_score: 91, relevance_reason: "earlier", used: true, used_at: 1.hour.ago)
      ChannelEvent.create!(channel: channel, event: solo, relevance_score: 10)
      rated = stub_rating(5)

      described_class.perform_now(channel.id)

      expect(rated).to be_empty
      expect(row(chat)).to have_attributes(relevance_score: 91, used: true, collapsed: true)
    end

    it "re-rates the whole item when one member is rated again explicitly" do
      [ episode, chat ].each { |e| ChannelEvent.create!(channel: channel, event: e, relevance_score: 40) }
      rated = stub_rating(77)

      described_class.perform_now(channel.id, [ chat.id ])

      expect(rated).to eq([ episode.id ])
      expect([ row(episode), row(chat) ].map(&:relevance_score)).to eq([ 77, 77 ])
    end
  end

  describe ProcessNewEventsJob do
    before do
      allow(EmbedEventsJob).to receive(:perform_now)
      clear_enqueued_jobs
    end

    it "clusters before it queues the rating" do
      fake_clustering({ %w[episode episode] => 3 })

      described_class.perform_now(user.id, [ episode.id, chat.id, solo.id ], rate: "sweep")

      expect(chat.reload.event_cluster).to eq(episode.reload.event_cluster)
      expect(episode.event_cluster).to be_present
      expect(solo.reload).to have_attributes(event_cluster_id: nil, clustered_at: be_present)
      expect(RateEventsJob).to have_been_enqueued.with(channel.id)
    end

    it "still queues the rating when the model is down, and leaves the events for the sweeper" do
      client = fake_clustering({})
      allow(client).to receive(:chat).and_raise(Ai::Client::ApiError, "503")

      described_class.perform_now(user.id, [ episode.id, chat.id ], rate: "explicit")

      expect(RateEventsJob).to have_been_enqueued.with(channel.id, [ episode.id, chat.id ])
      expect(chat.reload.clustered_at).to be_nil
    end

    it "embeds but does not cluster or rate without paid access" do
      stub_billing
      client = fake_clustering({ %w[episode episode] => 3 })
      episode.update_columns(embedding: nil)

      described_class.perform_now(user.id, [ episode.id, chat.id ], rate: "none")

      expect(EmbedEventsJob).to have_received(:perform_now).with([ episode.id ])
      expect(client.calls).to eq(0)
      expect(RateEventsJob).not_to have_been_enqueued
    end

    it "ignores ids of another user's events" do
      stranger = clustering_user("stranger")
      foreign = stranger.sources.create!(source_type: :manual, identifier: "manual", name: "Theirs", distance: 1)
                        .events.create!(external_id: "x", content: "episode of theirs", published_at: 1.day.ago, embedding: embedding_for(0))
      client = fake_clustering({ %w[episode episode] => 3 })

      described_class.perform_now(user.id, [ foreign.id ], rate: "explicit")

      expect(client.calls).to eq(0)
      expect(foreign.reload.clustered_at).to be_nil
      expect(RateEventsJob).not_to have_been_enqueued
    end
  end

  describe ClusterPendingEventsJob do
    it "queues what has no vector or no verdict yet, once it has settled" do
      clear_enqueued_jobs
      episode.update_columns(embedding: nil, created_at: 1.hour.ago, clustered_at: Time.current)
      chat.update_columns(created_at: 1.hour.ago)
      solo.update_columns(created_at: 1.minute.ago)

      described_class.perform_now

      expect(ProcessNewEventsJob).to have_been_enqueued.with(user.id, [ episode.id, chat.id ], rate: "none")
    end

    it "is scheduled, on a queue a worker listens to" do
      schedule = YAML.load_file(Rails.root.join("config/recurring.yml"))
      expect(schedule.dig("production", "cluster_pending_events", "class")).to eq("ClusterPendingEventsJob")
    end
  end
end
