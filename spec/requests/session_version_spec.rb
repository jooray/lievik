# frozen_string_literal: true

require "rails_helper"

# The web session is the cookie itself; users.session_version is what lets the
# server end one.
RSpec.describe "Web session version", type: :request do
  let(:user) { api_user }

  # A cookie with exactly these session values, made the way Rails makes them.
  def use_cookie(**values)
    allow_any_instance_of(SessionsController).to receive(:complete_authentication!) do |controller, _user|
      values.each { |key, value| controller.session[key] = value }
    end
    allow_any_instance_of(Nostr::AuthService).to receive_messages(verify_nip07_auth: user.pubkey_hex, find_or_create_user: user)
    post auth_nostr_callback_path, params: { signed_event: "{}" }
  end

  it "refuses a cookie issued before the field existed" do
    use_cookie(user_id: user.id)
    expect(session[:user_id]).to eq(user.id)

    get dashboard_path
    expect(response).to redirect_to(nostr_login_path)
  end

  it "accepts the current version and refuses it once the number changes" do
    use_cookie(user_id: user.id, session_version: user.session_version)
    get dashboard_path
    expect(response).to have_http_status(:ok)

    user.increment!(:session_version)
    get dashboard_path
    expect(response).to redirect_to(nostr_login_path)
  end

  it "stamps the version at login, and signing out ends every copy of the cookie" do
    allow_any_instance_of(Nostr::AuthService).to receive_messages(verify_nip07_auth: user.pubkey_hex, find_or_create_user: user)
    post auth_nostr_callback_path, params: { signed_event: "{}" }
    get dashboard_path
    expect(response).to have_http_status(:ok)
    copy = cookies.to_hash

    delete logout_path
    copy.each { |name, value| cookies[name] = value }
    get dashboard_path
    expect(response).to redirect_to(nostr_login_path)
  end
end
