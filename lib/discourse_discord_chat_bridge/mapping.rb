# frozen_string_literal: true

module DiscourseDiscordChatBridge
  class Mapping
    Entry = Struct.new(:discourse_id, :discord_id, keyword_init: true)
    SNOWFLAKE = /\A[1-9]\d{0,19}\z/

    def self.parse(value)
      entries = value.to_s.split("|").reject(&:blank?).map do |line|
        left, right, extra = line.split(":", -1).map(&:strip)
        unless !extra && left.to_s.match?(/\A[1-9]\d*\z/) && right.to_s.match?(SNOWFLAKE)
          raise ArgumentError, "Invalid Discord bridge mapping"
        end
        Entry.new(discourse_id: left.to_i, discord_id: right)
      end
      if entries.map(&:discourse_id).uniq.size != entries.size ||
           entries.map(&:discord_id).uniq.size != entries.size
        raise ArgumentError, "Discord bridge mappings must be one-to-one"
      end
      entries
    end

    def self.entries
      parse(SiteSetting.discord_bridge_mappings)
    rescue ArgumentError => error
      Rails.logger.warn("[discord-chat-bridge] #{error.message}")
      []
    end

    def self.for_discourse(id)
      entries.find { |entry| entry.discourse_id == id.to_i }
    end

    def self.for_discord(id)
      entries.find { |entry| entry.discord_id == id.to_s }
    end
  end
end
