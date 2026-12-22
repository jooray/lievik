# frozen_string_literal: true

require "rails_helper"

# Clusters on the web: a channel lists a cluster once, the event page shows the
# rest of the item and the suggestions, and every id goes through the caller's
# own events. The app API side is in spec/requests/api/v1.
RSpec.describe "Event clusters", type: :request do
  let!(:user) { clustering_user("owner") }
  let!(:stranger) { clustering_user("stranger") }
  let!(:rss) { user.sources.create!(source_type: :rss, identifier: "https://example.com/feed", name: "Podcast feed") }
  let!(:manual) { user.sources.create!(source_type: :manual, identifier: "manual", name: "Chat bot", distance: 1) }
  let!(:channel) { user.channels.create!(name: "News", language: "en", prompt: "criteria") }
  let!(:episode) { rss.events.create!(external_id: "ep", content: "EPISODE-BODY full show notes " * 3, published_at: 2.days.ago) }
  let!(:chat) { manual.events.create!(external_id: "chat", content: "CHAT-BODY new episode is out", published_at: 1.day.ago) }
  let!(:follow_up) { manual.events.create!(external_id: "fu", content: "FOLLOWUP-BODY bonus material", published_at: 1.day.ago) }
  let!(:foreign) do
    stranger.sources.create!(source_type: :manual, identifier: "manual", name: "Theirs", distance: 1)
            .events.create!(external_id: "x", content: "SECRET-STRANGER-CONTENT", published_at: 1.day.ago)
  end

  before do
    allow_any_instance_of(ApplicationController).to receive(:current_user).and_return(user)
    [ episode, chat, follow_up ].each { |e| ChannelEvent.create!(channel: channel, event: e, relevance_score: 90, relevance_reason: "fits") }
  end

  it "lists a cluster once in the channel, with the other member folded under it" do
    post merge_event_clusters_path, params: { event_ids: [ episode.id, chat.id ].to_json }
    expect(response).to have_http_status(:found)

    get channel_path(channel)

    expect(response).to have_http_status(:ok)
    expect(response.body.scan(/id="event-\d+"/).size).to eq(2)
    expect(response.body).to include("EPISODE-BODY", "+1 about the same item", "CHAT-BODY", "Chat bot")
    expect(ChannelEvents::Listing.new(channel).counts).to eq(used: 0, unused: 2)
    expect(Channels::PendingCounts.for([ channel ])).to eq(channel.id => 2)
  end

  it "still finds a collapsed member by search" do
    post merge_event_clusters_path, params: { event_ids: [ episode.id, chat.id ] }

    get channel_path(channel, search: "CHAT-BODY")

    expect(response.body).to include(%(id="event-#{chat.id}"))
  end

  it "shows the rest of the item and the suggestions on the event page, and acts on them" do
    post merge_event_clusters_path, params: { event_ids: [ episode.id, chat.id ] }
    suggestion = EventSimilarity.record!(user: user, a_id: episode.id, b_id: follow_up.id, level: 2, subject: "The podcast", reason: "A later bonus")

    get event_path(episode)
    expect(response.body).to include("About the same item", "CHAT-BODY", "Same project, different news", "FOLLOWUP-BODY", "A later bonus")

    post dismiss_event_similarity_path(suggestion)
    get event_path(episode)
    expect(response.body).not_to include("FOLLOWUP-BODY")

    post primary_event_cluster_path(chat)
    expect(episode.reload.event_cluster).to have_attributes(primary_event_id: chat.id, primary_locked: true)

    post detach_event_cluster_path(chat)
    expect(chat.reload).to have_attributes(event_cluster_id: nil, cluster_locked: true)
    expect(EventCluster.count).to eq(0)
  end

  it "shows the dashboard and the events list with a cluster chip" do
    post merge_event_clusters_path, params: { event_ids: [ episode.id, chat.id ] }

    get dashboard_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("EPISODE-BODY", "+1 about the same item")
    expect(response.body).not_to include("CHAT-BODY")

    get events_path
    expect(response.body).to include("EPISODE-BODY", "CHAT-BODY")
  end

  it "refuses another user's events" do
    foreign_second = foreign.source.events.create!(external_id: "y", content: "SECRET-STRANGER-CONTENT two", published_at: 1.day.ago)
    foreign_cluster = Clustering::Actions.new(stranger).merge([ foreign.id, foreign_second.id ]).cluster
    foreign_similarity = EventSimilarity.record!(user: stranger, a_id: foreign.id, b_id: foreign_second.id, level: 2)

    post merge_event_clusters_path, params: { event_ids: [ episode.id, foreign.id ] }
    expect(episode.reload.event_cluster_id).to be_nil
    expect(foreign.reload.event_cluster_id).to eq(foreign_cluster.id)

    post detach_event_cluster_path(foreign)
    expect(response).to have_http_status(:not_found)
    post primary_event_cluster_path(foreign_second)
    expect(response).to have_http_status(:not_found)
    post dismiss_event_similarity_path(foreign_similarity)
    expect(response).to have_http_status(:not_found)

    expect(foreign_cluster.reload).to have_attributes(events_count: 2, primary_locked: false)
    expect(foreign_similarity.reload.dismissed_at).to be_nil
  end
end
