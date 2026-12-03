# frozen_string_literal: true

require "net/http"
require "json"

module DiscourseDiscordChatBridge
  class DiscordClient
    class ApiError < StandardError; end
    class RateLimited < ApiError
      attr_reader :delay
      def initialize(delay)
        @delay = delay
        super("Discord rate limited the request")
      end
    end

    def create(channel, text, nonce:, reply_to: nil)
      payload = { content: text, allowed_mentions: { parse: [], replied_user: false },
                  nonce: nonce, enforce_nonce: true }
      if reply_to
        payload[:message_reference] = { message_id: reply_to, fail_if_not_exists: false }
      end
      request(Net::HTTP::Post, "/channels/#{channel}/messages", payload)
    end

    def edit(channel, id, text)
      request(Net::HTTP::Patch, "/channels/#{channel}/messages/#{id}",
              { content: text, allowed_mentions: { parse: [], replied_user: false } })
    end

    def delete(channel, id)
      request(Net::HTTP::Delete, "/channels/#{channel}/messages/#{id}")
    end

    private

    def request(method, path, payload = nil)
      token = SiteSetting.discord_bridge_bot_token
      raise ApiError, "Missing Discord bot token" if token.blank?
      uri = URI("https://discord.com/api/v10#{path}")
      req = method.new(uri)
      req["Authorization"] = "Bot #{token}"
      req["User-Agent"] = "DiscordBot (https://github.com/Bjorkan/discourse-discord-chat-bridge, 0.1.0)"
      req["Content-Type"] = "application/json"
      req.body = JSON.generate(payload) if payload
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 15) do |http|
        http.request(req)
      end
      case response.code.to_i
      when 204 then nil
      when 200..299 then JSON.parse(response.body)
      when 429
        delay = JSON.parse(response.body).fetch("retry_after", 1).to_f.ceil
        raise RateLimited.new([delay, 1].max)
      when 404
        return nil if [Net::HTTP::Delete, Net::HTTP::Patch].include?(method) &&
                      JSON.parse(response.body)["code"] == 10_008
        raise ApiError, "Discord HTTP 404"
      else
        raise ApiError, "Discord HTTP #{response.code}"
      end
    end
  end
end
