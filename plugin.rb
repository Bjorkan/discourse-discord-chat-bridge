# frozen_string_literal: true

# name: discourse-discord-chat-bridge
# about: Two-way bridge between Discourse Chat and Discord guild channels
# version: 0.1.0
# authors: babylai, Bjorkan
# url: https://github.com/Bjorkan/discourse-discord-chat-bridge

enabled_site_setting :discord_bridge_enabled

module ::DiscourseDiscordChatBridge
  PLUGIN_NAME = "discourse-discord-chat-bridge"
end

require_relative "lib/discourse_discord_chat_bridge/engine"

after_initialize do
  require_relative "lib/discourse_discord_chat_bridge/mapping"
  require_relative "lib/discourse_discord_chat_bridge/discord_client"
  require_relative "lib/discourse_discord_chat_bridge/bridge"

  %i[chat_message_created chat_message_edited chat_message_trashed chat_message_restored].each do |event|
    on(event) do |message, _channel, _user|
      next unless SiteSetting.discord_bridge_enabled?
      next if message.user_id == SiteSetting.discord_bridge_user_id
      next unless DiscourseDiscordChatBridge::Mapping.for_discourse(message.chat_channel_id)

      Jobs.enqueue(:discord_bridge_reconcile, chat_message_id: message.id)
    end
  end

  Discourse::Application.routes.append do
    post "/discord-bridge/events" => "discourse_discord_chat_bridge/events#create"
  end
end
