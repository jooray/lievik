# frozen_string_literal: true

# Clusters of events that are the same item (an episode from RSS, the Nostr
# post about it, the chat message announcing it). See AGENTS.md "Event clusters".
class CreateEventClusters < ActiveRecord::Migration[8.1]
  def change
    create_table :event_clusters do |t|
      t.references :user, null: false, foreign_key: true
      # No foreign key: the primary is re-picked (or the cluster dissolved) in
      # Event's destroy callback, and an FK would make the order matter.
      t.bigint :primary_event_id
      t.boolean :primary_locked, default: false, null: false
      t.integer :events_count, default: 0, null: false
      t.timestamps
    end

    add_reference :events, :event_cluster, index: true
    # Detached by hand: the automatic assignment never touches the event again.
    add_column :events, :cluster_locked, :boolean, default: false, null: false
    # NULL = not yet looked at by Clustering::Assigner.
    add_column :events, :clustered_at, :datetime
    # ISO 639-1, filled in as a by-product of the clustering verdict. A real
    # column, not metadata: json_extract comparisons are not portable.
    add_column :events, :language, :string, limit: 8
    add_index :events, [ :source_id, :clustered_at ]

    # One row per judged pair (event_id < other_event_id): the verdict cache,
    # and at level 2 ("same project, different news") the merge suggestions.
    create_table :event_similarities do |t|
      t.references :user, null: false, foreign_key: true
      t.bigint :event_id, null: false
      t.bigint :other_event_id, null: false
      t.integer :level, null: false
      t.string :subject
      t.text :reason
      t.datetime :dismissed_at
      t.timestamps
    end
    add_index :event_similarities, [ :event_id, :other_event_id ], unique: true
    add_index :event_similarities, :other_event_id

    # True on every cluster member's row except the one shown for that channel.
    add_column :channel_events, :collapsed, :boolean, default: false, null: false
  end
end
