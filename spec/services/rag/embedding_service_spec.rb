# frozen_string_literal: true

require "rails_helper"

# nomic-embed-text takes 2048 tokens and answers 500 "the input length exceeds
# the context length" beyond that. max_chars cannot guarantee it: Slovak runs
# to about twice as many tokens per character as English. An event left
# without a vector is invisible to Ask Content and to clustering.
RSpec.describe Rag::EmbeddingService do
  Response = Struct.new(:status, :body)

  let(:service) { described_class.new }
  let(:vector) { Array.new(768) { 0.1 } }

  def stub_ollama
    lengths = []
    client = double("httpx")
    allow(client).to receive(:post) do |_url, json:|
      lengths << json[:prompt].length
      yield json[:prompt]
    end
    allow(service).to receive(:http_client).and_return(client)
    lengths
  end

  it "shortens the text and tries again until it fits" do
    lengths = stub_ollama do |prompt|
      prompt.length > 2500 ? Response.new(500, '{"error":"the input length exceeds the context length"}') : Response.new(200, { embedding: vector }.to_json)
    end

    expect(service.embed("slovo " * 1000)).to eq(vector)
    expect(lengths.first).to eq(5999)
    expect(lengths.each_cons(2)).to all(satisfy { |longer, shorter| shorter < longer })
    expect(lengths.last).to be <= 2500
  end

  it "gives up with an EmbeddingError when even a short text does not fit" do
    stub_ollama { Response.new(500, '{"error":"the input length exceeds the context length"}') }

    expect { service.embed("slovo " * 1000) }.to raise_error(described_class::EmbeddingError)
  end

  it "does not retry other failures" do
    lengths = stub_ollama { Response.new(503, "overloaded") }

    expect { service.embed("text") }.to raise_error(described_class::EmbeddingError, /503/)
    expect(lengths.size).to eq(1)
  end
end
