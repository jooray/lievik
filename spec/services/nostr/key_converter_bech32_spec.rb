# frozen_string_literal: true

require "rails_helper"

# Pins every Bech32 use in Nostr::KeyConverter to NIP-19 vectors, so a bech32 gem
# bump that changes encode/decode behaviour fails here.
RSpec.describe Nostr::KeyConverter do
  let(:pubkey) { "3bf0c63fcb93463407af97a5e5ee64fa883d107ef9e558472c4eb9aaaefa459d" }
  let(:npub) { "npub180cvv07tjdrrgpa0j7j7tmnyl2yr6yr7l8j4s3evf6u64th6gkwsyjh6w6" }
  let(:pubkey2) { "82341f882b6eabcd2ba7f1ef90aad961cf074af15b9ef44a09f9d2a8fbfbe6a2" }
  let(:npub2) { "npub1sg6plzptd64u62a878hep2kev88swjh3tw00gjsfl8f237lmu63q0uf63m" }
  let(:privkey) { "67dea2ed018072d675f5415ecfaed7d2597555e202d85b3d65ea4e58d2d92ffa" }
  let(:nsec) { "nsec1vl029mgpspedva04g90vltkh6fvh240zqtv9k0t9af8935ke9laqsnlfe5" }
  let(:nprofile) { "nprofile1qqsrhuxx8l9ex335q7he0f09aej04zpazpl0ne2cgukyawd24mayt8gpp4mhxue69uhhytnc9e3k7mgpz4mhxue69uhkg6nzv9ejuumpv34kytnrdaksjlyr9p" }
  let(:event_id) { "b" * 64 }
  let(:relays) { [ "wss://r.x.com", "wss://djbas.sadkb.com" ] }

  it "encodes and decodes npub vectors" do
    expect(described_class.hex_to_npub(pubkey)).to eq(npub)
    expect(described_class.hex_to_npub(pubkey2)).to eq(npub2)
    expect(described_class.npub_to_hex(npub)).to eq(pubkey)
    expect(described_class.npub_to_hex(npub2)).to eq(pubkey2)
    expect(described_class.valid_npub?(npub)).to be(true)
  end

  it "rejects an npub with a broken checksum" do
    bad = npub.sub(/.\z/, "q")
    expect(described_class.valid_npub?(bad)).to be(false)
    expect(described_class.npub_to_hex(bad)).to be_nil
  end

  it "encodes and decodes the nsec vector" do
    expect(described_class.hex_to_nsec(privkey)).to eq(nsec)
    expect(described_class.nsec_to_hex(nsec)).to eq(privkey)
    expect(described_class.nsec_to_hex(nsec.sub(/.\z/, "q"))).to be_nil
  end

  it "round-trips note" do
    note = described_class.hex_to_note(event_id)
    expect(note).to start_with("note1")
    expect(described_class.note_to_hex(note)).to eq(event_id)
  end

  it "round-trips nevent with relay, author and kind" do
    nevent = described_class.hex_to_nevent(event_id, relay: relays.first, author_pubkey: pubkey, kind: 30023)
    expect(nevent).to start_with("nevent1")
    decoded = described_class.nevent_to_hex(nevent)
    expect(decoded).to include(event_id: event_id, author: pubkey, kind: 30023)
    expect(decoded[:relays]).to eq([ relays.first ])
  end

  it "round-trips naddr" do
    naddr = described_class.hex_to_naddr(kind: 30023, pubkey: pubkey, identifier: "my-article", relay: relays.first)
    expect(naddr).to start_with("naddr1")
    decoded = described_class.naddr_to_components(naddr)
    expect(decoded).to include(identifier: "my-article", pubkey: pubkey, kind: 30023)
    expect(decoded[:relays]).to eq([ relays.first ])
  end

  it "decodes the nprofile vector" do
    decoded = described_class.nprofile_to_components(nprofile)
    expect(decoded[:pubkey]).to eq(pubkey)
    expect(decoded[:relays]).to eq(relays)
  end

  it "decodes text TLV values as valid UTF-8, even when the encoder sent other bytes" do
    utf8 = described_class.hex_to_naddr(kind: 30023, pubkey: pubkey, identifier: "vom-tresor-zum-ökosystem", relay: relays.first)
    parsed = described_class.naddr_to_components(utf8)
    expect(parsed[:identifier]).to eq("vom-tresor-zum-ökosystem")
    expect(parsed[:identifier].encoding).to eq(Encoding::UTF_8)
    expect(parsed[:relays]).to eq([ relays.first ])
    expect(parsed[:relays].first.encoding).to eq(Encoding::UTF_8)

    latin1 = described_class.hex_to_naddr(kind: 30023, pubkey: pubkey, identifier: "zum-\xF6kosystem".b)
    identifier = described_class.naddr_to_components(latin1)[:identifier]
    expect(identifier).to be_valid_encoding
    expect(identifier).to eq("zum-?kosystem")
    expect { { input: "[referenced article: #{identifier}]" }.to_json }.not_to raise_error
  end
end
