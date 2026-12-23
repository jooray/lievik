# frozen_string_literal: true

require "rails_helper"

RSpec.describe Source do
  let(:user) { User.create!(npub: "npub1window", pubkey_hex: "c" * 64) }

  def source(**attrs)
    user.sources.create!({ source_type: :rss, identifier: "https://feed.example/#{SecureRandom.hex(4)}" }.merge(attrs))
  end

  it "imports the default 30 days when the form field was left empty" do
    expect(source(settings_import_days: "").reload.import_window).to eq(30.days)
  end

  it "imports the default 30 days for a source already stored with 0" do
    expect(source(settings: { "import_days" => 0 }).reload.import_window).to eq(30.days)
  end

  it "keeps the number the user chose" do
    expect(source(settings_import_days: "7").reload.import_window).to eq(7.days)
  end
end
