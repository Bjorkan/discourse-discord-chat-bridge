# frozen_string_literal: true

require "digest"
require "uri"

module DiscourseDiscordChatBridge
  class Bridge
    OUT = "discourse_to_discord"
    IN = "discord_to_discourse"

    def self.bridge_user
      user = User.find_by(id: SiteSetting.discord_bridge_user_id)
      user if user && user.id.positive? && user.active? && !user.staff? && !user.suspended? && !user.silenced?
    end

    def self.allowed?(channel, user)
      channel&.category_channel? && user && user.guardian.can_join_chat_channel?(channel)
    end

    def self.valid_event?(event)
      return false unless event.is_a?(Hash) && %w[create update delete].include?(event["type"])
      return false unless %w[channel_id message_id].all? { |key| event[key].is_a?(String) && event[key].match?(Mapping::SNOWFLAKE) }
      return true if event["type"] == "delete"
      event["author"].is_a?(String) && event["content"].is_a?(String) &&
        event["attachments"].is_a?(Array) && event["attachments"].all? { |url| url.is_a?(String) } &&
        (event["reply_to"].nil? || (event["reply_to"].is_a?(String) && event["reply_to"].match?(Mapping::SNOWFLAKE)))
    end

    def self.chunks(text)
      # Discord counts UTF-16 code units; keep surrogate pairs intact.
      chunks = [+""]; size = 0
      text.each_char do |char|
        length = char.ord > 0xffff ? 2 : 1
        if size + length > 2000
          chunks << +""
          size = 0
        end
        chunks.last << char
        size += length
      end
      chunks
    end

    def self.reconcile(id)
      DistributedMutex.synchronize("discord-bridge-out-#{id}") do
        message = Chat::Message.with_deleted.find_by(id: id)
        next unless message
        next if message.user_id == SiteSetting.discord_bridge_user_id
        mapping = Mapping.for_discourse(message.chat_channel_id)
        next unless mapping && allowed?(message.chat_channel, bridge_user)
        next if DiscordBridgedMessage.exists?(chat_message_id: id, direction: IN)
        rows = DiscordBridgedMessage.where(chat_message_id: id, direction: OUT).order(:ordinal).to_a
        # Never move existing messages into a newly configured destination.
        next if rows.any? { |row| row.discord_channel_id != mapping.discord_id }
        client = DiscordClient.new
        if message.deleted_at.present?
          rows.each { |row| client.delete(row.discord_channel_id, row.discord_message_id); row.destroy! }
          next
        end
        next unless bridge_user.guardian.can_see_chat_message_thread?(message)
        text = "**#{message.user.username}:** #{message.message}"
        if message.uploads.exists?
          text += "\n[Attachments available in Discourse; files are not mirrored]"
        end
        parts = chunks(text)
        reply = DiscordBridgedMessage.where(chat_message_id: message.in_reply_to_id,
                                            discord_channel_id: mapping.discord_id).order(:ordinal).first
        parts.each_with_index do |part, ordinal|
          row = rows.find { |item| item.ordinal == ordinal }
          if row
            next if client.edit(row.discord_channel_id, row.discord_message_id, part)
            row.destroy!
          end
          nonce = Digest::SHA256.hexdigest("#{Discourse.base_url}:#{id}:#{ordinal}:#{message.updated_at.to_f}")[0, 25]
          result = client.create(mapping.discord_id, part, nonce: nonce,
                                 reply_to: ordinal.zero? ? reply&.discord_message_id : nil)
          DiscordBridgedMessage.create!(chat_message_id: id, direction: OUT, ordinal: ordinal,
                                        discord_channel_id: mapping.discord_id, discord_message_id: result.fetch("id"))
        end
        rows.select { |row| row.ordinal >= parts.size }.each do |row|
          client.delete(row.discord_channel_id, row.discord_message_id)
          row.destroy!
        end
      end
    end

    def self.receive(event)
      mapping = Mapping.for_discord(event["channel_id"])
      return unless mapping
      channel = Chat::Channel.find_by(id: mapping.discourse_id)
      user = bridge_user
      return unless allowed?(channel, user)
      DistributedMutex.synchronize("discord-bridge-in-#{event["message_id"]}") do
        row = DiscordBridgedMessage.find_by(discord_channel_id: mapping.discord_id,
                                           discord_message_id: event["message_id"])
        next if row && row.direction != IN
        guardian = user.guardian
        if row
          message = Chat::Message.find_by(id: row.chat_message_id, chat_channel_id: channel.id, user_id: user.id)
          next unless message
          params = { message_id: message.id, channel_id: channel.id }
          result = case event["type"]
          when "update"
            Chat::UpdateMessage.call(guardian: guardian,
              params: params.merge(message: raw(event), upload_ids: message.upload_ids))
          when "delete"
            Chat::TrashMessage.call(guardian: guardian, params: params)
          end
          raise "Discord bridge update failed" if result&.failure?
        elsif event["type"] == "create"
          reply = DiscordBridgedMessage.find_by(discord_channel_id: mapping.discord_id,
                                               discord_message_id: event["reply_to"])
          reply_id = Chat::Message.find_by(id: reply&.chat_message_id, chat_channel_id: channel.id)&.id
          DiscordBridgedMessage.transaction do
            message = ChatSDK::Message.create(raw: raw(event), channel_id: channel.id,
              guardian: guardian, enforce_membership: true, in_reply_to_id: reply_id)
            DiscordBridgedMessage.create!(chat_message_id: message.id, direction: IN,
                                          discord_channel_id: mapping.discord_id, discord_message_id: event["message_id"])
          end
        end
      end
    end

    def self.raw(event)
      # Do not let remote users impersonate local mentions or inject markup into the author prefix.
      author = event["author"].gsub(/[^\p{L}\p{N} _.-]/, "").strip.first(80).presence || "Discord"
      body = event["content"].gsub("@", "@\u200B")
      links = event["attachments"].filter_map do |url|
        uri = URI.parse(url)
        url if uri.scheme == "https" && %w[cdn.discordapp.com media.discordapp.net].include?(uri.host) &&
               uri.userinfo.nil? && !url.match?(/[\s<>]/)
      rescue URI::InvalidURIError
        nil
      end
      (["**#{author} (Discord):** #{body}"] + links).join("\n")
    end
  end
end
