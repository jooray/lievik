# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Leaving the login page", type: :request do
  before { allow(Nip46SupervisorJob).to receive(:perform_later) }

  it "consumes the pending nostrconnect session so the listener can stop" do
    get nostr_login_path
    pending = NostrAuthSession.active.where(authenticated_pubkey: nil).last
    expect(pending).to be_present

    post auth_nostr_cancel_path

    expect(response).to have_http_status(:no_content)
    expect(NostrAuthSession.active.where(id: pending.id)).to be_empty
  end

  it "is harmless without a pending login" do
    post auth_nostr_cancel_path
    expect(response).to have_http_status(:no_content)
  end
end
