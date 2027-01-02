# frozen_string_literal: true

require "rails_helper"

# DNS rebinding: the name passes the check as a public address, then answers
# 127.0.0.1. The socket must go to the address that was checked.
RSpec.describe Nostr::WebsocketConnection do
  let(:dialled) { [] }

  before do
    allow(Socket).to receive(:tcp) do |host, *|
      dialled << host
      raise Errno::ECONNREFUSED
    end
  end

  def open_relay(url = "wss://rebind.example") = described_class.open(URI.parse(url), deadline: 5.seconds.from_now)

  it "dials the checked addresses and resolves the name once" do
    answers = [ [ "93.184.216.34", "1.1.1.1" ], [ "127.0.0.1" ] ]
    allow(Resolv).to receive(:getaddresses) { answers.shift }

    expect(open_relay).to be_nil
    expect(dialled).to eq([ "93.184.216.34", "1.1.1.1" ])
  end

  it "refuses a host when any of its addresses is private" do
    allow(Resolv).to receive(:getaddresses).and_return([ "93.184.216.34", "192.168.18.7" ])

    expect(open_relay).to be_nil
    expect(open_relay("ws://127.0.0.1:3000")).to be_nil
    expect(dialled).to be_empty
  end

  it "refuses addresses that carry a private IPv4 address inside an IPv6 one" do
    %w[::ffff:127.0.0.1 ::127.0.0.1 ::1 64:ff9b::7f00:1 64:ff9b:1::7f00:1 2002:7f00:1:: 2001::1 fec0::1 fd00::1 fe80::1].each do |address|
      allow(Resolv).to receive(:getaddresses).and_return([ address ])
      expect(open_relay).to be_nil, address
    end
    expect(dialled).to be_empty
  end

  it "keeps the name for Host and for TLS" do
    allow(Resolv).to receive(:getaddresses).and_return([ "1.1.1.1" ])
    client, server = Socket.pair(:UNIX, :STREAM, 0)
    allow(client).to receive(:setsockopt)
    allow(Socket).to receive(:tcp).with("1.1.1.1", 80, connect_timeout: anything).and_return(client)
    server.write("HTTP/1.1 400 Bad Request\r\n\r\n")
    open_relay("ws://relay.example/")
    expect(server.read).to include("Host: relay.example\r\n")

    tls = nil
    allow(Socket).to receive(:tcp).and_return(client)
    allow(described_class).to receive(:connect_tls) { |_, host, _| tls = host; raise IOError }
    open_relay
    expect(tls).to eq("rebind.example")
  end
end
