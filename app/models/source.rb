# frozen_string_literal: true

class Source < ApplicationRecord
  DEFAULT_IMPORT_DAYS = 30

  attribute :settings, :json, default: -> { {} }

  belongs_to :user
  has_many :events, dependent: :destroy

  enum :source_type, { nostr: 0, manual: 1, rss: 2 }

  # A pasted npub often carries surrounding whitespace, which otherwise defeats
  # both the validation below and the ingestion service's prefix check.
  before_validation :normalize_identifier

  validates :identifier, presence: true
  validates :identifier, uniqueness: { scope: [ :user_id, :source_type ] }
  validates :distance, inclusion: { in: 0..10 }
  validate :nostr_identifier_is_decodable, if: :nostr?

  # virtual accessors for settings
  def settings_include_replies
    settings["include_replies"]
  end

  def settings_include_replies=(value)
    self.settings["include_replies"] = ActiveModel::Type::Boolean.new.cast(value)
  end

  def settings_include_reposts
    settings["include_reposts"]
  end

  def settings_include_reposts=(value)
    self.settings["include_reposts"] = ActiveModel::Type::Boolean.new.cast(value)
  end

  def settings_import_days
    settings["import_days"].to_i.nonzero?
  end

  def settings_import_days=(value)
    # The form sends "" for an empty field. Stored as 0 it would mean "import
    # nothing older than now", so the source would stay empty for good.
    self.settings["import_days"] = value.to_i.positive? ? value.to_i : nil
  end

  # How far back ingestion looks when the user did not say.
  def import_window
    (settings_import_days || DEFAULT_IMPORT_DAYS).days
  end

  # What the UI calls this source (web views via ApplicationHelper#source_label,
  # and the app API). The name is optional and the auto-created "manual" source
  # has none, so never show `name` raw.
  def display_label
    return name if name.present?

    case source_type
    when "manual" then I18n.t("app.source_label.manual")
    else identifier.presence&.truncate(30) || I18n.t("app.source_label.unnamed")
    end
  end

  # Default settings for new sources
  after_initialize :set_default_settings, if: :new_record?

  def self.default_settings
    {
      "include_replies" => false,
      "include_reposts" => true,
      "import_days" => 30
    }
  end

  private

  def set_default_settings
    self.settings ||= self.class.default_settings
  end

  def normalize_identifier
    self.identifier = identifier.strip if identifier.is_a?(String)
  end

  # A nostr source is only usable if its identifier actually decodes to a
  # pubkey. Storing an undecodable one just breaks that source's recurring
  # ingestion for good, so reject it up front.
  def nostr_identifier_is_decodable
    return if identifier.blank?

    value = identifier.to_s.strip
    return if Nostr::KeyConverter.valid_hex_pubkey?(value)
    return if Nostr::KeyConverter.valid_npub?(value)

    errors.add(:identifier, :invalid_npub)
  end
end
