# frozen_string_literal: true

module ::DiscourseDiscordChatBridge
  class Engine < ::Rails::Engine
    engine_name PLUGIN_NAME
    isolate_namespace DiscourseDiscordChatBridge
  end
end
