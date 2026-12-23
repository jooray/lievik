# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Channel content page", type: :request do
  it "shows a draft instead of failing on its missing publish date" do
    user = User.create!(npub: "npub1draftshow", pubkey_hex: "d" * 64, display_name: "Draft")
    channel = user.channels.create!(name: "Letter", language: "en")
    content = channel.channel_contents.create!(user: user, title: "Unfinished", content: "Text")
    allow_any_instance_of(ApplicationController).to receive(:current_user).and_return(user)

    get channel_content_path(channel, content)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Unfinished", "Draft")
  end
end
