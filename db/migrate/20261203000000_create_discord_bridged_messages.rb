# frozen_string_literal: true

class CreateDiscordBridgedMessages < ActiveRecord::Migration[8.0]
  def change
    create_table :discord_bridged_messages do |t|
      t.bigint :chat_message_id, null: false
      t.string :discord_channel_id, null: false
      t.string :discord_message_id, null: false
      t.string :direction, null: false
      t.integer :ordinal, null: false, default: 0
      t.timestamps null: false
    end
    add_index :discord_bridged_messages, %i[discord_channel_id discord_message_id],
              unique: true, name: "idx_discord_bridge_remote"
    add_index :discord_bridged_messages, %i[chat_message_id direction ordinal],
              unique: true, name: "idx_discord_bridge_local"
  end
end
