# frozen_string_literal: true

module Channels
  # When each channel last had something marked used ("sent"), keyed by channel
  # id. One grouped query. Shared by the web channel list and the app API, so
  # both front ends show the same "last sent" date.
  module LastSent
    def self.for(channels)
      ids = channels.map(&:id)
      return {} if ids.empty?

      ChannelEvent.where(channel_id: ids, used: true).where.not(used_at: nil).group(:channel_id).maximum(:used_at)
    end
  end
end
