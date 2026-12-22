# frozen_string_literal: true

require "rails_helper"

# Incremental clustering (Clustering::Candidates → Verifier → Assigner).
# Content starts with a "topic" word; the fake model calls two posts the same
# item when its table says so (spec/support/clustering_helpers.rb).
RSpec.describe Clustering::Assigner do
  let!(:user) { clustering_user }
  let!(:rss) { user.sources.create!(source_type: :rss, identifier: "https://example.com/feed", name: "Feed") }
  let!(:nostr) { user.sources.create!(source_type: :nostr, identifier: "a" * 64, name: "Notes") }
  let!(:manual) { user.sources.create!(source_type: :manual, identifier: "manual", name: "Manual", distance: 1) }

  def event(source, content, axis: 0, at: 1.day.ago)
    source.events.create!(external_id: SecureRandom.uuid, content: content, published_at: at, embedding: embedding_for(axis))
  end

  def assign(*events)
    assigner = described_class.new(user)
    events.map { |e| assigner.call(e.reload) }
  end

  it "groups the feed item, the note and the chat message about one episode, feed item first" do
    fake_clustering({ %w[episode episode] => 3 })
    episode = event(rss, "episode full show notes, quite a bit longer than the rest")
    note = event(nostr, "episode is out")
    chat = event(manual, "episode announced in the group")

    assign(episode, note, chat)

    cluster = episode.reload.event_cluster
    expect(cluster.events).to contain_exactly(episode, note, chat)
    expect(cluster).to have_attributes(primary_event_id: episode.id, events_count: 3)
    expect([ episode, note, chat ].map { |e| e.reload.clustered_at }).to all(be_present)
  end

  it "keeps 'same project, different news' apart and remembers it as a suggestion" do
    fake_clustering({ %w[launch update] => 2 })
    launch = event(nostr, "launch of the project")
    update = event(nostr, "update adds a feature to the project")

    assign(launch, update)

    expect(update.reload.event_cluster_id).to be_nil
    suggestions = Clustering::Actions.new(user).suggestions_for(update)
    expect(suggestions.map { |_row, other| other }).to eq([ launch ])
  end

  it "finds a pair by a shared link when the embeddings are far apart (translations)" do
    fake_clustering({ %w[clanok article] => 3 }, languages: { "clanok" => "sk", "article" => "en" })
    slovak = event(nostr, "clanok o veci", axis: 1)
    english = event(nostr, "article about the thing", axis: 2)
    link = LinkedContent.create!(url: "https://example.com/post")
    [ slovak, english ].each { |e| EventLink.create!(event: e, linked_content: link, link_type: :url) }

    assign(slovak, english)

    expect(english.reload.event_cluster).to eq(slovak.reload.event_cluster)
    expect(english.event_cluster).to be_present
    expect([ slovak.language, english.language ]).to eq(%w[sk en])
  end

  # Seen on production data: a chat message announcing two apps matched both
  # and glued their clusters into one of eight events.
  it "does not chain two clusters together through an event that matches both" do
    fake_clustering({
      %w[alpha alpha] => 3, %w[beta beta] => 3,
      %w[alpha both] => 3, %w[beta both] => 3
    })
    alpha = [ event(rss, "alpha article, the long one"), event(nostr, "alpha note") ]
    beta = [ event(rss, "beta article, the long one"), event(nostr, "beta note") ]
    both = event(manual, "both alpha and beta were released")

    assign(*alpha, *beta, both)

    expect(alpha.first.reload.event_cluster).not_to eq(beta.first.reload.event_cluster)
    expect(EventCluster.count).to eq(2)
    expect(EventCluster.all.map(&:events_count).sort).to eq([ 2, 3 ])
  end

  it "joins a cluster only when the event matches its primary, not just a member" do
    fake_clustering({ %w[main main] => 3, %w[main side] => 3, %w[side tangent] => 3 })
    main = event(rss, "main article with all the detail")
    side = event(manual, "side remark about main")
    tangent = event(manual, "tangent")

    assign(main, side, tangent)

    expect(side.reload.event_cluster).to eq(main.reload.event_cluster)
    expect(tangent.reload.event_cluster_id).to be_nil
  end

  it "leaves events outside the date window and events detached by hand alone" do
    client = fake_clustering({ %w[episode episode] => 3 })
    old = event(rss, "episode from last year", at: 60.days.ago)
    detached = event(nostr, "episode but detached")
    detached.update!(cluster_locked: true)
    fresh = event(nostr, "episode today")

    assign(fresh)

    expect(fresh.reload.event_cluster_id).to be_nil
    expect(fresh.clustered_at).to be_present
    expect(client.calls).to eq(0)
    expect([ old, detached ].map { |e| e.reload.event_cluster_id }).to all(be_nil)
  end

  it "never pays for the same pair twice" do
    client = fake_clustering({ %w[launch update] => 2 })
    launch = event(nostr, "launch")
    update = event(nostr, "update")
    assign(launch, update)
    calls = client.calls

    update.update_columns(clustered_at: nil)
    assign(update)

    expect(client.calls).to eq(calls)
  end

  it "never offers another user's events as candidates" do
    client = fake_clustering({ %w[episode episode] => 3 })
    stranger = clustering_user("stranger")
    foreign_source = stranger.sources.create!(source_type: :nostr, identifier: "b" * 64, name: "Other")
    foreign = event(foreign_source, "episode of somebody else")
    mine = event(nostr, "episode of mine")

    assign(mine)

    expect(client.calls).to eq(0)
    expect(foreign.reload.event_cluster_id).to be_nil
  end

  it "offers a post published minutes apart even when nothing else connects them (translations)" do
    client = fake_clustering({ %w[clanok article] => 3 })
    at = 3.days.ago
    slovak = event(nostr, "clanok o veci", axis: 1, at: at)
    english = event(nostr, "article about the thing", axis: 2, at: at + 4.minutes)
    unrelated = event(nostr, "article about something else, hours later", axis: 5, at: at + 5.hours)

    assign(slovak, english, unrelated)

    expect(english.reload.event_cluster).to eq(slovak.reload.event_cluster)
    expect(english.event_cluster.events_count).to eq(2)
    expect(unrelated.reload.event_cluster_id).to be_nil
    expect(client.calls).to eq(1)
  end

  # A batch loads its events up front; an earlier event of the batch may have
  # clustered a later one already. Seen live: the stale copy "stole" two events
  # out of a cluster of three and left the third in a cluster of one.
  it "does not re-cluster an event from a stale copy" do
    fake_clustering({ %w[same same] => 3 })
    stale = [ event(nostr, "same thing one"), event(nostr, "same thing two"), event(nostr, "same thing three") ].map { |e| Event.find(e.id) }

    assigner = described_class.new(user)
    stale.reverse_each { |e| assigner.call(e) }

    expect(EventCluster.count).to eq(1)
    expect(EventCluster.first.events_count).to eq(3)
  end
end
