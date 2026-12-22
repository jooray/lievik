# frozen_string_literal: true

# A stand-in for the chat model behind Clustering::Verifier: the verdict for a
# pair is looked up by the two posts' "topic" (the first word of the content),
# so a spec reads as a table of which topics are the same item.
module ClusteringHelpers
  class FakeClusteringClient
    attr_reader :calls

    # levels: { ["episode", "episode"] => 3, ["episode", "project"] => 2 }
    # languages: { "episode-en" => "en" } keyed by the first word.
    def initialize(levels, languages: {})
      @levels = levels.transform_keys(&:sort)
      @languages = languages
      @calls = 0
    end

    def chat(messages:, **)
      @calls += 1
      payload = JSON.parse(messages.last[:content])
      new_topic = topic(payload["new_post"]["text"])
      {
        language: @languages[new_topic] || "en",
        candidates: payload["candidates"].map do |candidate|
          other = topic(candidate["text"])
          { id: candidate["id"], level: @levels.fetch([ new_topic, other ].sort, 0), language: @languages[other] || "en", subject: other, reason: "fake" }
        end
      }.to_json
    end

    private

    def topic(text) = text.to_s.split.first.to_s.split("-").first
  end

  def fake_clustering(levels, languages: {})
    client = FakeClusteringClient.new(levels, languages: languages)
    allow(Ai::Client).to receive(:new).and_call_original
    allow(Ai::Client).to receive(:new).with(use_case: Clustering::Verifier.use_case).and_return(client)
    client
  end

  # A unit vector along one axis: events given the same axis are candidates
  # for each other (similarity 1.0), different axes are not (0.0).
  def embedding_for(axis)
    Array.new(8) { |i| i == axis ? 1.0 : 0.0 }.pack("f*")
  end

  def clustering_user(name = "cluster")
    User.create!(npub: "npub1#{name}", pubkey_hex: Digest::SHA256.hexdigest(name), display_name: name)
  end
end

RSpec.configure { |config| config.include ClusteringHelpers }
