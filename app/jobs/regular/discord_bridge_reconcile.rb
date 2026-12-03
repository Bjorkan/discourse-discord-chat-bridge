# frozen_string_literal: true

module Jobs
  class DiscordBridgeReconcile < ::Jobs::Base
    def execute(args)
      return unless SiteSetting.discord_bridge_enabled?
      DiscourseDiscordChatBridge::Bridge.reconcile(args[:chat_message_id])
    rescue DiscourseDiscordChatBridge::DiscordClient::RateLimited => error
      attempt = args[:attempt].to_i
      raise if attempt >= 8
      Jobs.enqueue_in(error.delay.seconds, :discord_bridge_reconcile,
                      chat_message_id: args[:chat_message_id], attempt: attempt + 1)
    end
  end
end
