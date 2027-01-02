# frozen_string_literal: true

# Both come from a pasted bunker:// link: relay_url is a JSON list of up to six
# relays, secret is encrypted and so longer than what was pasted. MariaDB's
# varchar(255) was too short and the login answered 500.
class WidenNostrAuthSessionsLinkColumns < ActiveRecord::Migration[8.1]
  def up
    change_column :nostr_auth_sessions, :relay_url, :text, null: false
    change_column :nostr_auth_sessions, :secret, :text, null: false
  end

  def down
    change_column :nostr_auth_sessions, :relay_url, :string, null: false
    change_column :nostr_auth_sessions, :secret, :string, null: false
  end
end
