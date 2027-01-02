# frozen_string_literal: true

# A relay and a NIP-46 signer in one fake socket. It decodes the frames
# Nip46Supervisor#serve_relay really writes, answers as a signer would (encrypted
# and signed kind-24133 events) and hands the replies back through #next_frame,
# so the specs exercise the whole handshake and not single methods.
class FakeSignerRelay
  attr_reader :methods_seen, :signing_requests
  attr_accessor :idle_ticks

  # user:         keypair that signs events
  # claims:       pubkey returned by get_public_key (default: the user's own)
  # sign:         ->(unsigned, relay) { signed event, or { "error" => "..." } }
  def initialize(auth_session, user:, signer: Nostr::Keygen.new.generate_key_pair, claims: nil, sign: nil)
    @auth_session = auth_session
    @user = user
    @signer = signer
    @claims = claims || user.public_key.to_s
    @sign = sign || ->(unsigned, relay) { relay.sign_as(user, unsigned) }
    @queue = []
    @methods_seen = []
    @signing_requests = []
    @idle_ticks = 0
  end

  def signer_pubkey = @signer.public_key.to_s

  # Signs exactly what it is given, like a signer does.
  def sign_as(keypair, unsigned)
    Nostr::Event.new(
      pubkey: keypair.public_key.to_s, created_at: unsigned["created_at"], kind: unsigned["kind"],
      tags: unsigned["tags"], content: unsigned["content"]
    ).sign(keypair.private_key).to_h.then { |event| JSON.parse(event.to_json) }
  end

  def write(frame)
    type, *rest = JSON.parse(unmask(frame))
    case type
    when "REQ"
      @sub_id = rest.first
      # nostrconnect: the signer speaks first and proves the secret.
      reply("id" => SecureRandom.hex(8), "result" => @auth_session.secret) if @auth_session.nostrconnect?
    when "EVENT"
      answer(rest.first)
    end
  end

  def close = nil

  def next_frame
    frame = @queue.shift
    @idle_ticks = frame ? 0 : @idle_ticks + 1
    frame || :idle
  end

  private

  def answer(event)
    request = JSON.parse(Nostr::Nip44.decrypt(conversation_key, event["content"]))
    @methods_seen << request["method"]
    case request["method"]
    when "connect" then reply("id" => request["id"], "result" => "ack")
    when "get_public_key" then reply("id" => request["id"], "result" => @claims)
    when "sign_event"
      unsigned = JSON.parse(request["params"].first)
      @signing_requests << unsigned
      signed = @sign.call(unsigned, self)
      if signed.is_a?(Hash) && signed.key?("error")
        reply("id" => request["id"], "result" => "", "error" => signed["error"])
      else
        reply("id" => request["id"], "result" => signed.is_a?(String) ? signed : JSON.generate(signed))
      end
    end
  end

  def reply(message)
    event = Nostr::Event.new(
      pubkey: signer_pubkey, created_at: Time.current.to_i, kind: 24_133,
      tags: [ [ "p", @auth_session.temp_pubkey ] ],
      content: Nostr::Nip44.encrypt(conversation_key, JSON.generate(message))
    ).sign(@signer.private_key).to_h
    @queue << [ "EVENT", @sub_id, JSON.parse(event.to_json) ]
  end

  def conversation_key
    @conversation_key ||= Nostr::Nip44.conversation_key(@signer.private_key.to_s, @auth_session.temp_pubkey)
  end

  def unmask(frame)
    bytes = frame.bytes
    length = bytes[1] & 0x7f
    offset = 2
    if length == 126
      length = (bytes[2] << 8) | bytes[3]
      offset = 4
    end
    mask = bytes[offset, 4]
    bytes[offset + 4, length].each_with_index.map { |b, i| b ^ mask[i % 4] }.pack("C*").force_encoding("UTF-8")
  end
end

module SupervisorHelpers
  # Runs the supervisor's relay loop against the fake until nothing is left to say.
  def run_supervisor(auth_session, relay)
    supervisor = Nostr::Nip46Supervisor.new(stop_deadline: 30)
    client = Nostr::Nip46Client.new(NostrAuthSession.new(relay_url: auth_session.relay_url))
    allow(supervisor).to receive(:read_frame) do
      supervisor.send(:refresh_registry)
      frame = relay.next_frame
      supervisor.instance_variable_set(:@stopping, true) if relay.idle_ticks > 4
      frame
    end
    supervisor.send(:refresh_registry)
    supervisor.send(:serve_relay, auth_session.relay_urls.first, relay, client)
    auth_session.reload
  end
end

RSpec.configure { |config| config.include SupervisorHelpers }
