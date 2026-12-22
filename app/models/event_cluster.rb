# frozen_string_literal: true

# A set of one user's events that are the same item: the podcast episode from
# RSS, the Nostr note announcing it and the chat message about it. Built by
# Clustering::Assigner, edited by hand through Clustering::Actions.
#
# The cluster belongs to the events, not to a channel ("is it the same thing"
# does not depend on the channel), but which member a channel *shows* does:
# `representative_for(channel)` prefers a member in the channel's language, and
# `sync_channel_events!` marks every other member's row `collapsed`.
class EventCluster < ApplicationRecord
  belongs_to :user
  belongs_to :primary_event, class_name: "Event", optional: true
  has_many :events, dependent: :nullify

  # Which member carries the most information, best first: a feed item or a
  # long-form article beats the note announcing it, which beats a pasted chat
  # message; within a tier the longer text wins.
  SOURCE_RANK = { "rss" => 0, "nostr" => 1, "manual" => 2 }.freeze

  def self.richness_key(event)
    tier = event.long_form? ? 0 : SOURCE_RANK.fetch(event.source.source_type, 3)
    [ tier, -event.content.to_s.length, event.id ]
  end

  def members
    @members ||= events.includes(:source).to_a
  end

  def reset_members!
    @members = nil
  end

  # The member a channel lists. A primary picked by hand wins everywhere;
  # otherwise a member written in the channel's language goes first (the Slovak
  # and the English version of one post are one cluster), then the richest.
  def representative_for(channel, among: members)
    return nil if among.empty?
    return primary_event if primary_locked && primary_event && among.include?(primary_event)

    language = channel&.language.to_s
    among.min_by do |event|
      mismatch = language.present? && event.language.present? && event.language != language ? 1 : 0
      [ mismatch, *self.class.richness_key(event) ]
    end
  end

  # Call after any change of membership. Re-counts, re-picks the primary
  # (unless it was picked by hand and is still a member), dissolves a cluster
  # that is down to one event, and brings channel_events in line.
  def refresh!
    reset_members!

    if members.size < 2
      dissolve!
      return nil
    end

    keep = primary_locked && members.any? { |event| event.id == primary_event_id }
    assign_attributes(
      events_count: members.size,
      primary_event_id: keep ? primary_event_id : members.min_by { |event| self.class.richness_key(event) }.id,
      primary_locked: keep
    )
    # What an event's JSON says about its cluster changed for every member, so
    # every member has to show up in the app's next sync.
    events.update_all(updated_at: Time.current) if changed?
    save!
    association(:primary_event).reset
    sync_channel_events!
    self
  end

  def dissolve!
    member_ids = events.pluck(:id)
    now = Time.current
    Event.where(id: member_ids).update_all(event_cluster_id: nil, updated_at: now)
    ChannelEvent.where(event_id: member_ids, collapsed: true).update_all(collapsed: false, updated_at: now)
    destroy!
  end

  # Per channel: one row is shown, the rest are collapsed under it. An item
  # that was already used stays used when a late duplicate arrives, and a
  # member without a score of its own takes the shown one, so the threshold
  # and the app's sync see one consistent item.
  #
  # Every write bumps updated_at (the app API syncs on it) and only rows that
  # actually change are written.
  def sync_channel_events!(only_channel: nil)
    reset_members!
    by_id = members.index_by(&:id)
    rows = ChannelEvent.where(event_id: by_id.keys)
    rows = rows.where(channel_id: only_channel.id) if only_channel
    channels = Channel.where(id: rows.map(&:channel_id).uniq).index_by(&:id)
    now = Time.current

    rows.group_by(&:channel_id).each do |channel_id, channel_rows|
      present = channel_rows.filter_map { |row| by_id[row.event_id] }
      shown = representative_for(channels[channel_id], among: present)
      shown_row = channel_rows.find { |row| row.event_id == shown.id }
      used_at = channel_rows.select(&:used).filter_map(&:used_at).min

      channel_rows.each do |row|
        changes = {}
        collapsed = row.event_id != shown.id
        changes[:collapsed] = collapsed if row.collapsed != collapsed
        if used_at && !row.used
          changes[:used] = true
          changes[:used_at] = used_at
        end
        if row.relevance_score.nil? && shown_row.relevance_score
          changes[:relevance_score] = shown_row.relevance_score
          changes[:relevance_reason] = shown_row.relevance_reason
          changes[:rating_details] = (shown_row.rating_details || {}).merge("cluster_id" => id, "copied_from_event_id" => shown.id)
        end
        row.update!(changes.merge(updated_at: now)) if changes.any?
      end
    end
  end
end
