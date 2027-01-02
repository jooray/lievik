# frozen_string_literal: true

require "securerandom"

module Nostr
  class AuthService
    # Approval window: the QR/listener stays valid only this long. Kept short so
    # an abandoned login frees its worker thread and capacity slot quickly rather
    # than pinning them for the old 30-minute TTL.
    SESSION_EXPIRY = ENV.fetch("NOSTR_AUTH_WINDOW_MINUTES", 5).to_i.minutes
    NIP07_MAX_AGE = 5.minutes
    NIP07_CONTENT = "Sign in to Lievik"
    HTTP_AUTH_KIND = 27_235

    # Named by the proof a NIP-46 signer gives while logging in. No route answers
    # here: it keeps this proof apart from the app's own.
    LOGIN_PROOF_PATH = "/login/nip46"
    # Asked for in the nostrconnect:// link, so the signer can approve the proof
    # together with the connection. Not kind 22242: Amber treats that as relay
    # auth and refuses it without a prompt when its relay whitelist is in use.
    PERMISSIONS = "get_public_key,sign_event:#{HTTP_AUTH_KIND}"

    # A bunker:// link is untrusted input: every relay in it is a name we resolve
    # and a host we connect to.
    MAX_BUNKER_RELAYS = 4
    MAX_BUNKER_SECRET = 512

    def initialize
      @config = Rails.application.config_for(:lievik)
      @auth_relays = @config.dig(:nostr, :auth_relays) ||
                     [ @config.dig(:nostr, :auth_relay) ].compact.presence ||
                     [ "wss://relay.nsec.app" ]
    end

    # Generate NIP-46 connection URI for QR code.
    #
    # NIP-46's optional `url` and `image` metadata: Amber shows that icon and site
    # next to "Lievik" on its approval screen. The signer fetches the image itself,
    # so it must be a public absolute URL (a localhost one just doesn't load).
    def generate_connect_uri
      keygen = ::Nostr::Keygen.new
      keypair = keygen.generate_key_pair
      secret = SecureRandom.hex(32)
      session_id = SecureRandom.uuid

      pubkey_hex = keypair.public_key.to_s
      privkey_hex = keypair.private_key.to_s

      auth_session = NostrAuthSession.create!(
        session_id: session_id,
        temp_pubkey: pubkey_hex,
        temp_privkey: privkey_hex,
        secret: secret,
        relay_url: @auth_relays.to_json,
        expires_at: SESSION_EXPIRY.from_now
      )

      # Build nostrconnect URI with multiple relay params
      app_name = "Lievik"
      relay_params = @auth_relays.map { |r| "relay=#{CGI.escape(r)}" }.join("&")
      uri = "nostrconnect://#{pubkey_hex}?#{relay_params}&secret=#{secret}&name=#{CGI.escape(app_name)}&perms=#{PERMISSIONS}"
      uri += "&url=#{CGI.escape(canonical_url)}&image=#{CGI.escape("#{canonical_url}/icon.png")}"

      {
        uri: uri,
        session_id: session_id,
        relay_urls: @auth_relays
      }
    end

    # Start a signer-initiated (bunker://) login. The user pastes a URI naming
    # the signer and its relays, so unlike nostrconnect we already know who we
    # are talking to and we send the first message.
    #
    # Returns { session_id:, relay_urls: } or nil when the URI is unusable.
    def start_bunker_session(bunker_uri)
      pointer = KeyConverter.parse_bunker_uri(bunker_uri)
      return nil if pointer.nil? || pointer[:secret].to_s.length > MAX_BUNKER_SECRET

      # Talk to the signer's relays *and* ours. The pointer is stored as the
      # signer advertised it, but transport unions both: a signer that advertises
      # one relay which is down is otherwise unreachable, and our auth relays are
      # already known-good for ephemeral kind-24133 traffic.
      relays = Security::EgressGuard.filter_relay_urls(pointer[:relays].first(MAX_BUNKER_RELAYS) | @auth_relays, max: 6)
      return nil if relays.empty?

      keypair = ::Nostr::Keygen.new.generate_key_pair
      session_id = SecureRandom.uuid

      NostrAuthSession.create!(
        session_id: session_id,
        flow: "bunker",
        signer_pubkey: pointer[:pubkey],
        temp_pubkey: keypair.public_key.to_s,
        temp_privkey: keypair.private_key.to_s,
        # A bunker URI may carry no secret. `secret` is NOT NULL and the
        # nostrconnect flow compares against it, so store a value that can never
        # equal a signer's reply and let the bunker branch decide what to send.
        secret: pointer[:secret].presence || "",
        relay_url: relays.to_json,
        expires_at: SESSION_EXPIRY.from_now
      )

      { session_id: session_id, relay_urls: relays }
    end

    # Check if a NIP-46 session has been authenticated
    def check_session(session_id)
      auth_session = NostrAuthSession.active.find_by(session_id: session_id)
      return nil unless auth_session

      if auth_session.authenticated?
        { authenticated: true, pubkey: auth_session.authenticated_user_pubkey }
      else
        { authenticated: false }
      end
    end

    # Find or create user from pubkey (called after successful auth)
    def find_or_create_user(pubkey_hex)
      npub = KeyConverter.hex_to_npub(pubkey_hex)

      # Two browser tabs (or a retried callback) can hit this at the same moment
      # for one pubkey; find_or_initialize_by then races into RecordNotUnique and
      # 500s the callback. create_or_find_by! lets the unique index arbitrate.
      user = ::User.find_by(pubkey_hex: pubkey_hex)
      user ||= begin
        ::User.create!(pubkey_hex: pubkey_hex, npub: npub)
      rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid => e
        # The other login won; adopt its record rather than blowing up the callback.
        ::User.find_by(pubkey_hex: pubkey_hex) || raise(e)
      end

      if user.previously_new_record?
        # Create the manual source for genuinely new users only, and tolerate a
        # concurrent login having created it already.
        begin
          user.sources.create!(
            source_type: :manual,
            identifier: "manual",
            name: "Manual entries",
            description: "Manually entered content",
            distance: 1
          )
        rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
          Rails.logger.info("Manual source already exists for user #{user.id}")
        end
      end

      # Profile fetching is sequential relay IO (seconds per relay) — it happens
      # in the background so login itself stays fast.
      RefreshUserProfileJob.perform_later(user.id) if user.display_name.blank?

      user
    end

    # Verify a recent NIP-07 proof bound to a challenge stored in the Rails session.
    #
    # The `domain` tag must name our configured host, so a proof signed for
    # another site can never be presented here. The app API passes the content its
    # contract names (`content:` takes one value or a list).
    def verify_nip07_auth(signed_event, challenge, content: NIP07_CONTENT)
      return false if signed_event.blank? || challenge.blank?

      begin
        event_data = JSON.parse(signed_event)
        return false unless EventValidator.valid?(event_data, kind: 22_242)
        return false unless event_data["created_at"].between?(NIP07_MAX_AGE.ago.to_i, 1.minute.from_now.to_i)
        return false unless Array(content).include?(event_data["content"])
        return false unless event_data["tags"].include?([ "challenge", challenge ])

        signed_domain = Array(event_data["tags"]).find { |t| t.is_a?(Array) && t.first == "domain" }&.second
        unless signed_domain.is_a?(String) && signed_domain.casecmp?(domain)
          Rails.logger.warn("NIP-07 proof signed for #{signed_domain.inspect}, expected #{domain.inspect}")
          return false
        end

        event_data["pubkey"].downcase
      rescue JSON::ParserError, TypeError => e
        Rails.logger.error("NIP-07 auth verification failed: #{e.message}")
        false
      end
    end

    # Verify a NIP-98 HTTP-auth proof (kind 27235) for the app's token
    # endpoint: the native apps sign this instead of a kind-22242 proof,
    # because signers such as Amber treat 22242 as NIP-42 relay auth (scoped to
    # a `relay` tag, subject to a relay whitelist) and may refuse it silently.
    #
    # The `u` tag must name `url` (scheme ignored: TLS ends at the proxy), the
    # `method` tag POST, and the `challenge` tag the challenge we issued, which
    # makes the proof single-use. Returns the pubkey hex, or false.
    def verify_http_auth(signed_event, challenge, url:)
      return false if signed_event.blank? || challenge.blank? || url.blank?

      event_data = JSON.parse(signed_event)
      return false unless EventValidator.valid?(event_data, kind: HTTP_AUTH_KIND)
      return false unless event_data["created_at"].between?(NIP07_MAX_AGE.ago.to_i, 1.minute.from_now.to_i)
      return false unless event_data["tags"].include?([ "challenge", challenge ])

      tag = ->(name) { Array(event_data["tags"]).find { |t| t.is_a?(Array) && t.first == name }&.second.to_s }
      return false unless tag.call("method").casecmp?("POST")
      return false unless same_endpoint?(tag.call("u"), url)

      event_data["pubkey"].downcase
    rescue JSON::ParserError, TypeError, URI::InvalidURIError => e
      Rails.logger.error("HTTP auth verification failed: #{e.message}")
      false
    end

    # What a NIP-46 signer must sign before its get_public_key answer counts: that
    # answer is only a claim, and anyone can write a signer that names any key.
    # Shared format with Nostr Emanator.
    def login_proof_template(pubkey_hex, challenge)
      {
        "pubkey" => pubkey_hex,
        "created_at" => Time.current.to_i,
        "kind" => HTTP_AUTH_KIND,
        "tags" => [ [ "u", login_proof_url ], [ "method", "POST" ], [ "challenge", challenge ] ],
        "content" => NIP07_CONTENT
      }
    end

    # `signed` is the sign_event result: the event as JSON, or already parsed.
    # Extra tags are fine (some signers add one), a second `u`, `method` or
    # `challenge` is not.
    def valid_login_proof?(signed, pubkey_hex, challenge)
      event = signed.is_a?(String) ? JSON.parse(signed) : signed
      return false unless event.is_a?(Hash) && pubkey_hex.present?
      return false unless verify_http_auth(event.to_json, challenge, url: login_proof_url) == pubkey_hex

      names = event["tags"].filter_map { |tag| tag.first if tag.is_a?(Array) }
      event["content"] == NIP07_CONTENT && %w[u method challenge].all? { |name| names.count(name) == 1 }
    rescue JSON::ParserError
      false
    end

    # Where this install lives, from the configuration (APP_URL) and never from
    # the request: X-Forwarded-Host is the client's to choose, and with it a proof
    # signed for another site would pass here.
    def canonical_url = @config.dig(:app, :canonical_url).chomp("/")

    # The host a login proof's "domain" tag must name.
    def domain = URI(canonical_url).host

    # Cleanup expired sessions
    def cleanup_expired_sessions
      NostrAuthSession.cleanup_expired!
    end

    private

    def login_proof_url = "#{canonical_url}#{LOGIN_PROOF_PATH}"

    # Host and path, case-insensitive host; scheme and port are left out
    # because TLS ends at the reverse proxy.
    def same_endpoint?(signed, expected)
      a = URI.parse(signed)
      b = URI.parse(expected)
      a.host.present? && a.host.casecmp?(b.host.to_s) && a.path.chomp("/") == b.path.chomp("/") && a.query.blank?
    end
  end
end
