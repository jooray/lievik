# frozen_string_literal: true

# The web session lives in the cookie, so the server could not end one. The
# cookie now carries this number and dies when the number changes; cookies from
# before this release carry none and are refused too.
class AddSessionVersionToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :session_version, :integer, null: false, default: 1
  end
end
