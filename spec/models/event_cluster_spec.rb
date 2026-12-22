# frozen_string_literal: true

require "rails_helper"

# A cluster is one item: one row per channel, one rating, one "used".
RSpec.describe EventCluster do
  include ActiveSupport::Testing::TimeHelpers

  let!(:user) { clustering_user }
  let!(:rss) { user.sources.create!(source_type: :rss, identifier: "https://example.com/feed", name: "Feed") }
  let!(:manual) { user.sources.create!(source_type: :manual, identifier: "manual", name: "Manual", distance: 1) }
  let!(:english) { rss.events.create!(external_id: "en", content: "The English article, long " * 5, published_at: 2.days.ago, language: "en") }
  let!(:slovak) { rss.events.create!(external_id: "sk", content: "Slovensky clanok", published_at: 2.days.ago, language: "sk") }
  let!(:chat) { manual.events.create!(external_id: "chat", content: "Chat message about it", published_at: 1.day.ago, language: "sk") }
  let!(:en_channel) { user.channels.create!(name: "EN", language: "en", prompt: "x") }
  let!(:sk_channel) { user.channels.create!(name: "SK", language: "sk", prompt: "x") }
  let(:actions) { Clustering::Actions.new(user) }

  def row(channel, event) = ChannelEvent.find_by(channel: channel, event: event)

  def rate(channel, event, score, used: false)
    ChannelEvent.create!(channel: channel, event: event, relevance_score: score, relevance_reason: "r#{score}", used: used, used_at: used ? 1.hour.ago : nil)
  end

  it "shows each channel the member in its own language, the richest overall as primary" do
    [ english, slovak, chat ].each { |e| rate(en_channel, e, 80) && rate(sk_channel, e, 70) }

    cluster = actions.merge([ english.id, slovak.id, chat.id ]).cluster

    expect(cluster.primary_event).to eq(english)
    expect(ChannelEvent.where(channel: en_channel).visible.map(&:event)).to eq([ english ])
    # Two Slovak members: the feed item outranks the chat message.
    expect(ChannelEvent.where(channel: sk_channel).visible.map(&:event)).to eq([ slovak ])
  end

  it "shows a primary picked by hand in every channel" do
    [ english, slovak ].each { |e| rate(sk_channel, e, 70) }
    actions.merge([ english.id, slovak.id ])

    actions.set_primary(english.id)

    expect(ChannelEvent.where(channel: sk_channel).visible.map(&:event)).to eq([ english ])
  end

  it "keeps an item used when a late duplicate joins, and gives it the item's score" do
    rate(en_channel, english, 85, used: true)
    late = ChannelEvent.create!(channel: en_channel, event: chat)

    actions.merge([ english.id, chat.id ])

    expect(late.reload).to have_attributes(used: true, collapsed: true, relevance_score: 85)
    expect(late.rating_details).to include("copied_from_event_id" => english.id)
  end

  it "marks the whole cluster used or unused with any one member, and reports only the asked rows" do
    [ english, slovak ].each { |e| rate(en_channel, e, 80) }
    other_channel_row = rate(sk_channel, english, 80)
    actions.merge([ english.id, slovak.id ])
    before = row(en_channel, slovak).updated_at

    travel_to(1.minute.from_now) do
      expect(en_channel.channel_events.where(event_id: english.id).mark_all_used!).to eq(1)
    end

    expect(row(en_channel, slovak)).to have_attributes(used: true)
    # The app's sync finds changes by updated_at.
    expect(row(en_channel, slovak).updated_at).to be > before
    expect(other_channel_row.reload.used).to be(false)

    row(en_channel, slovak).mark_unused!
    expect(row(en_channel, english).used).to be(false)
  end

  it "dissolves when one event is left, and un-collapses its rows" do
    [ english, slovak ].each { |e| rate(en_channel, e, 80) }
    cluster = actions.merge([ english.id, slovak.id ]).cluster

    result = actions.detach(slovak.id)

    expect(result.cluster).to be_nil
    expect(EventCluster.exists?(cluster.id)).to be(false)
    expect(english.reload.event_cluster_id).to be_nil
    expect(slovak.reload).to have_attributes(event_cluster_id: nil, cluster_locked: true)
    expect(ChannelEvent.where(collapsed: true)).to be_empty
  end

  it "survives its primary being deleted" do
    cluster = actions.merge([ english.id, slovak.id, chat.id ]).cluster

    english.destroy!

    expect(cluster.reload).to have_attributes(primary_event_id: slovak.id, events_count: 2)
    user.destroy!
    expect(EventCluster.count).to eq(0)
  end

  it "merges whole clusters and ignores another user's ids" do
    stranger = clustering_user("stranger")
    foreign = stranger.sources.create!(source_type: :manual, identifier: "manual", name: "Theirs", distance: 1)
                      .events.create!(external_id: "x", content: "Not yours", published_at: 1.day.ago)
    extra = manual.events.create!(external_id: "extra", content: "Another mention", published_at: 1.day.ago)
    actions.merge([ english.id, slovak.id ])
    actions.merge([ chat.id, extra.id ])

    cluster = actions.merge([ slovak.id, extra.id, foreign.id ]).cluster

    expect(cluster.events).to contain_exactly(english, slovak, chat, extra)
    expect(EventCluster.count).to eq(1)
    expect(foreign.reload.event_cluster_id).to be_nil
    expect(actions.merge([ english.id, foreign.id ])).not_to be_ok
  end
end
