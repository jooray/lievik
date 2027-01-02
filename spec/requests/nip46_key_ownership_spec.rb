# frozen_string_literal: true

require "rails_helper"

# get_public_key is a claim made by a program the visitor controls. A login may
# only follow from a signature by that key over this session's challenge.
RSpec.describe "NIP-46 logins prove key ownership", type: :request do
  let(:user_key) { Nostr::Keygen.new.generate_key_pair }
  let(:other_key) { Nostr::Keygen.new.generate_key_pair }
  let(:signer_key) { Nostr::Keygen.new.generate_key_pair }
  let(:victim) { other_key.public_key.to_s }

  before do
    use_memory_cache
    allow(Nip46SupervisorJob).to receive(:perform_later)
    allow(RefreshUserProfileJob).to receive(:perform_later)
    allow(Resolv).to receive(:getaddresses).and_return([ "1.1.1.1" ])
  end

  def bunker_link = "bunker://#{signer_key.public_key}?relay=wss%3A%2F%2Frelay.example&secret=s3cr3t"

  def start(front, flow)
    if front == :web
      flow == :bunker ? post(auth_nostr_bunker_path, params: { bunker_uri: bunker_link }) : get(nostr_login_path)
    else
      flow == :bunker ? post("/api/v1/auth/bunker", params: { bunker_uri: bunker_link }, as: :json) : post("/api/v1/auth/nostrconnect", as: :json)
      @poll = { session_id: json["session_id"], poll_token: json["poll_token"], device_name: "spec" }
    end
    expect(response).to have_http_status(:ok)
    NostrAuthSession.order(:id).last
  end

  # The pubkey the front end ends up signed in as, or nil.
  def signed_in_pubkey(front)
    if front == :web
      get auth_nostr_poll_path
      polled = json["authenticated"]
      get auth_nostr_callback_path
      user = User.find_by(id: session[:user_id])
      expect(polled).to be(user.present?)
      user&.pubkey_hex
    else
      post "/api/v1/auth/poll", params: @poll, as: :json
      json.dig("user", "pubkey_hex")
    end
  end

  %i[web api].product(%i[nostrconnect bunker]).each do |front, flow|
    context "#{front}, #{flow}" do
      def relay_for(auth_session, **options)
        FakeSignerRelay.new(auth_session, user: user_key, signer: signer_key, **options)
      end

      it "signs in the key that signed the challenge" do
        auth_session = start(front, flow)
        relay = relay_for(auth_session)
        run_supervisor(auth_session, relay)

        expect(signed_in_pubkey(front)).to eq(user_key.public_key.to_s)
        expect(relay.signing_requests.size).to eq(1)
      end

      it "refuses a signer that names somebody else's pubkey" do
        auth_session = start(front, flow)
        run_supervisor(auth_session, relay_for(auth_session, claims: victim))

        expect(auth_session.authenticated_user_pubkey).to be_nil
        expect(auth_session.consumed_at).to be_present
        expect(signed_in_pubkey(front)).to be_nil
        expect(User.exists?(pubkey_hex: victim)).to be(false)
        expect(ApiToken.count).to eq(0)
      end

      it "refuses a signer that names somebody else and never signs" do
        auth_session = start(front, flow)
        run_supervisor(auth_session, relay_for(auth_session, claims: victim, sign: ->(*) { { "error" => "no" } }))

        expect(auth_session.authenticated_user_pubkey).to be_nil
        expect(signed_in_pubkey(front)).to be_nil
      end
    end
  end

  describe "the signed event" do
    # Every forgery is offered by a signer that claims the victim's pubkey,
    # unless the forgery is about something else.
    def forged(claims: nil, &sign)
      auth_session = start(:api, :nostrconnect)
      run_supervisor(auth_session, FakeSignerRelay.new(auth_session, user: user_key, signer: signer_key, claims: claims, sign: sign))
      expect(auth_session.consumed_at).to be_present
      [ auth_session.authenticated_user_pubkey, signed_in_pubkey(:api) ]
    end

    def recomputed(event) = event.merge("id" => Nostr::EventValidator.event_id(event))

    it "is refused with the victim's pubkey pasted over our own signature" do
      expect(forged(claims: victim) { |u, r| r.sign_as(user_key, u).merge("pubkey" => victim) }).to eq([ nil, nil ])
      expect(forged(claims: victim) { |u, r| recomputed(r.sign_as(user_key, u).merge("pubkey" => victim)) }).to eq([ nil, nil ])
    end

    it "is refused with a wrong id, no signature, or when it is not an event" do
      expect(forged { |u, r| r.sign_as(user_key, u).merge("id" => "0" * 64) }).to eq([ nil, nil ])
      expect(forged { |u, r| r.sign_as(user_key, u).except("sig") }).to eq([ nil, nil ])
      expect(forged { |*| "not json" }).to eq([ nil, nil ])
      expect(forged { |*| "[]" }).to eq([ nil, nil ])
    end

    it "is refused for another challenge, address, kind, content or time" do
      replace = ->(u, name, value) { u.merge("tags" => u["tags"].map { |t| t[0] == name ? [ name, value ] : t }) }
      {
        "another challenge" => ->(u) { replace.(u, "challenge", SecureRandom.hex(32)) },
        "another site" => ->(u) { replace.(u, "u", "https://evil.example/login/nip46") },
        "the app's own proof" => ->(u) { replace.(u, "u", "https://lievik.cypherpunk.today/api/v1/auth/token") },
        "no address" => ->(u) { u.merge("tags" => u["tags"].reject { |t| t[0] == "u" }) },
        "two addresses" => ->(u) { u.merge("tags" => u["tags"] + [ [ "u", "https://evil.example/login/nip46" ] ]) },
        "another method" => ->(u) { replace.(u, "method", "GET") },
        "relay auth" => ->(u) { u.merge("kind" => 22_242) },
        "another content" => ->(u) { u.merge("content" => "") },
        "too old" => ->(u) { u.merge("created_at" => 6.minutes.ago.to_i) },
        "from the future" => ->(u) { u.merge("created_at" => 5.minutes.from_now.to_i) }
      }.each do |name, change|
        expect(forged { |u, r| r.sign_as(user_key, change.(u)) }).to eq([ nil, nil ]), name
      end
    end

    it "is refused when it was made for another session" do
      stolen = nil
      first = start(:api, :nostrconnect)
      run_supervisor(first, FakeSignerRelay.new(first, user: other_key, signer: signer_key, sign: ->(u, r) { stolen = r.sign_as(other_key, u) }))
      expect(first.authenticated_user_pubkey).to eq(victim)

      expect(forged(claims: victim) { |*| stolen }).to eq([ nil, nil ])
    end

    it "may carry a tag the signer added" do
      auth_session = start(:api, :nostrconnect)
      sign = ->(u, r) { r.sign_as(user_key, u.merge("tags" => u["tags"] + [ [ "client", "Signer" ] ])) }
      run_supervisor(auth_session, FakeSignerRelay.new(auth_session, user: user_key, signer: signer_key, sign: sign))
      expect(signed_in_pubkey(:api)).to eq(user_key.public_key.to_s)
    end
  end

  it "asks for the agreed event, once" do
    auth_session = start(:api, :nostrconnect)
    relay = FakeSignerRelay.new(auth_session, user: user_key, signer: signer_key)
    run_supervisor(auth_session, relay)

    expect(relay.signing_requests.size).to eq(1)
    expect(relay.signing_requests.first).to include(
      "kind" => 27_235, "pubkey" => user_key.public_key.to_s, "content" => "Sign in to Lievik",
      "tags" => [ [ "u", "https://lievik.cypherpunk.today/login/nip46" ], [ "method", "POST" ],
                  [ "challenge", a_string_matching(/\A[0-9a-f]{64}\z/) ] ]
    )
  end

  it "keeps login material out of the request log" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    logged = filter.filter("bunker_uri" => bunker_link, "signed_event" => "{}", "session_id" => "x", "poll_token" => "y")
    expect(logged.values).to all(eq("[FILTERED]"))
  end

  it "uses the configured domain on the login page, whatever the request says" do
    get nostr_login_path, headers: { "X-Forwarded-Host" => "evil.example" }
    expect(response.body).to include('data-nostr-login-domain="lievik.cypherpunk.today"')
  end
end
