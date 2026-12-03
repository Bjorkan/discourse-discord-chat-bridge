# frozen_string_literal: true

module DiscourseDiscordChatBridge
  class EventsController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    skip_before_action :check_xhr
    skip_before_action :verify_authenticity_token
    skip_before_action :redirect_to_login_if_required

    def create
      return head :forbidden unless SiteSetting.discord_bridge_enabled?
      secret = SiteSetting.discord_bridge_gateway_secret
      supplied = request.headers["X-Discord-Bridge-Secret"].to_s
      return head :forbidden if secret.bytesize < 32 ||
        !ActiveSupport::SecurityUtils.secure_compare(supplied, secret)
      return head :payload_too_large if request.content_length.to_i > 131_072
      request.body.rewind
      body = request.body.read(131_073)
      return head :payload_too_large if body.bytesize > 131_072
      event = JSON.parse(body)
      return head :bad_request unless Bridge.valid_event?(event)
      Bridge.receive(event)
      head :ok
    rescue JSON::ParserError
      head :bad_request
    end
  end
end
