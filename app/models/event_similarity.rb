# frozen_string_literal: true

# The AI's verdict on one pair of a user's events (Clustering::Verifier).
# Stored once per unordered pair, smaller id first. Level 3 pairs are what
# clusters are built from; level 2 pairs are offered as merge suggestions.
class EventSimilarity < ApplicationRecord
  UNRELATED = 0
  SAME_TOPIC = 1
  SAME_PROJECT = 2
  SAME_ITEM = 3

  belongs_to :user
  belongs_to :event
  belongs_to :other_event, class_name: "Event"

  validates :level, inclusion: { in: UNRELATED..SAME_ITEM }
  validates :other_event_id, uniqueness: { scope: :event_id }

  scope :involving, ->(event_ids) { where(event_id: event_ids).or(where(other_event_id: event_ids)) }
  scope :suggestions, -> { where(level: SAME_PROJECT, dismissed_at: nil) }

  def self.ordered(a_id, b_id)
    a_id < b_id ? [ a_id, b_id ] : [ b_id, a_id ]
  end

  def self.between(a_id, b_id)
    first, second = ordered(a_id, b_id)
    find_by(event_id: first, other_event_id: second)
  end

  # Never downgrades a pair the user has acted on: a dismissed suggestion stays
  # dismissed when the pair is judged again.
  def self.record!(user:, a_id:, b_id:, level:, subject: nil, reason: nil)
    first, second = ordered(a_id, b_id)
    row = find_or_initialize_by(event_id: first, other_event_id: second)
    row.assign_attributes(user: user, level: level, subject: subject.to_s.truncate(250).presence, reason: reason.to_s.truncate(1000).presence)
    row.save!
    row
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    between(a_id, b_id)
  end

  def counterpart_id(event_id)
    event_id == self.event_id ? other_event_id : self.event_id
  end

  def same_item? = level == SAME_ITEM
end
