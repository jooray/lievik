# frozen_string_literal: true

require "rails_helper"

RSpec.describe Nostr::AuthService do
  let(:keypair) { Nostr::Keygen.new.generate_key_pair }
  let(:challenge) { SecureRandom.hex(32) }
  let(:host) { "lievik.cypherpunk.today" } # config/lievik.yml

  def signed_proof(proof_challenge = challenge, domain: host)
    tags = [ [ "challenge", proof_challenge ] ]
    tags << [ "domain", domain ] if domain
    event = Nostr::Event.new(
      pubkey: keypair.public_key.to_s,
      created_at: Time.current.to_i,
      kind: 22242,
      tags: tags,
      content: "Sign in to Lievik"
    )
    event.sign(keypair.private_key).to_h.to_json
  end

  it "returns the signing pubkey for a valid server challenge" do
    expect(described_class.new.verify_nip07_auth(signed_proof, challenge)).to eq(keypair.public_key.to_s)
  end

  it "rejects a proof for another challenge" do
    expect(described_class.new.verify_nip07_auth(signed_proof("other"), challenge)).to be(false)
  end

  it "rejects a modified proof" do
    proof = JSON.parse(signed_proof)
    proof["content"] = "modified"

    expect(described_class.new.verify_nip07_auth(proof.to_json, challenge)).to be(false)
  end

  describe "domain binding" do
    it "accepts a proof signed for the expected host" do
      proof = signed_proof(domain: "lievik.cypherpunk.today")

      expect(described_class.new.verify_nip07_auth(proof, challenge))
        .to eq(keypair.public_key.to_s)
    end

    it "rejects a proof signed for a different host" do
      proof = signed_proof(domain: "evil.example")

      expect(described_class.new.verify_nip07_auth(proof, challenge))
        .to be(false)
    end

    it "matches the host case-insensitively" do
      proof = signed_proof(domain: "Lievik.Cypherpunk.Today")

      expect(described_class.new.verify_nip07_auth(proof, challenge))
        .to eq(keypair.public_key.to_s)
    end

    it "rejects a proof with no domain tag" do
      expect(described_class.new.verify_nip07_auth(signed_proof(domain: nil), challenge)).to be(false)
    end
  end

  # The validator has to check the id and the signature independently: each one
  # alone can be made to look right for a forged event.
  it "checks both the id and the signature of a NIP-07 and a NIP-98 proof" do
    service = described_class.new
    url = "https://#{host}/api/v1/auth/token"
    nip98 = Nostr::Event.new(pubkey: keypair.public_key.to_s, created_at: Time.current.to_i, kind: 27_235, content: "",
      tags: [ [ "u", url ], [ "method", "POST" ], [ "challenge", challenge ] ]).sign(keypair.private_key).to_h.to_json
    verify = lambda do |change|
      [ service.verify_nip07_auth(change.(JSON.parse(signed_proof)).to_json, challenge),
        service.verify_http_auth(change.(JSON.parse(nip98)).to_json, challenge, url: url) ]
    end
    with_id = ->(event) { event.merge("id" => Nostr::EventValidator.event_id(event)) }
    victim = Nostr::Keygen.new.generate_key_pair.public_key.to_s

    expect(verify.(->(e) { e })).to eq([ keypair.public_key.to_s ] * 2)
    [ ->(e) { e.merge("pubkey" => victim) },
      ->(e) { with_id.(e.merge("pubkey" => victim)) },
      ->(e) { with_id.(e.merge("created_at" => e["created_at"] - 1)) },
      ->(e) { e.merge("id" => "0" * 64) },
      ->(e) { e.merge("sig" => "0" * 128) } ].each { |forgery| expect(verify.(forgery)).to eq([ false, false ]) }
  end

  it "rejects malformed tags without raising" do
    proof = JSON.parse(signed_proof)
    proof["tags"] = "not-an-array"

    expect { described_class.new.verify_nip07_auth(proof.to_json, challenge) }.not_to raise_error
    expect(described_class.new.verify_nip07_auth(proof.to_json, challenge)).to be(false)
  end
end
