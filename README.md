# Discourse Discord Chat Bridge

Two-way bridge between Discourse Chat and Discord guild text channels. This fork replaces the original transport entirely; it is a Discourse plugin plus a small Discord Gateway companion service.

## Features

- One-to-one channel mappings (Discord snowflakes are stored as strings).
- Text, author attribution, replies where the target is already mapped, edits and deletions in both directions.
- Discord bot and webhook messages are ignored; the dedicated Discourse user is excluded from outbound relays.
- Long outbound text is split into Discord-sized chunks. Discord mentions are disabled, and inbound @mentions are neutralized.
- Discord attachments are relayed as CDN links; Discourse uploads are not copied (an omission note is displayed).
- Stored message IDs, per-message locks, Discord nonces and HTTP 429 retries reduce duplicate deliveries.

## Install

Add to your Discourse Docker app.yml under hooks.after_code:

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/Bjorkan/discourse-discord-chat-bridge.git
```

Rebuild with `cd /var/discourse && ./launcher rebuild app`. Enable Discourse Chat. Create a dedicated ordinary non-staff user (e.g. discord_bridge), with permission to chat in each mapped category; do not use a normal human account. Join the desired chat channels with this user.

Create an application and bot at https://discord.com/developers/applications. Enable **Message Content Intent** on the Bot page. Invite it using the bot scope, with View Channel, Send Messages, and Read Message History permissions on the desired channels only. Administrator and Manage Messages are not needed. Enable Discord Developer Mode and copy each channel ID.

In Discourse Admin → Settings configure:

| Setting | Value |
|---|---|
| discord_bridge_enabled | Enable after configuration |
| discord_bridge_bot_token | Discord bot token |
| discord_bridge_gateway_secret | Random shared secret, at least 32 characters (openssl rand -hex 32) |
| discord_bridge_user_id | Numeric ID of dedicated Discourse account |
| discord_bridge_mappings | One mapping per list entry: Discourse channel ID:Discord channel ID |

Example mapping: `42:123456789012345678`. Only category channels are supported; duplicate or malformed mappings disable mapping resolution until fixed.

## Gateway companion

Run one gateway instance outside the Discourse Rails process. From the repository:

```sh
cd gateway
cp .env.example .env
# Edit .env (do not commit it; restrict permissions).
chmod 600 .env
docker compose up -d --build
docker compose logs -f
```

Use the same bot token and shared secret as in Discourse, the HTTPS Discourse base URL, and a comma-separated allowlist of Discord channel IDs. Both allowlists must agree. No public inbound port is required on the companion. It connects to Discord's Gateway and sends authenticated HTTPS POSTs to /discord-bridge/events on Discourse. The plugin sends outbound messages through Discord's REST API.

## Verify

Send a text message each way, reply to an already mirrored message, edit it and delete it. Confirm no loops, no mass mentions, and that unmapped channels are ignored. Test with private test channels first; access permissions are independent across the two platforms, so inform users and audit both memberships before enabling.

## Development

```sh
node --test gateway/relay.test.mjs
node --check gateway/index.mjs
# inside a Discourse development checkout:
bin/rspec plugins/discourse-discord-chat-bridge/spec
```

## Limitations

This initial port needs end-to-end testing against a real Discourse and Discord server before production. Gateway queues are in memory, not durable; missed events during outages are not backfilled. Discord CDN attachment URLs can expire; no binary transfer, reactions, thread mirroring, rich embed conversion, identity mapping or moderation sync beyond relayed message deletion. Long Markdown blocks may split mid-formatting. Discord replies to missing targets degrade to normal messages. Discord-side deletion of a bot-authored outbound copy does not delete the original Discourse message. Changes to channel mappings do not migrate historical messages; stop the bridge and review existing mappings before remapping. Repeated failures are logged rather than silently retried forever. Rate-limit retries and nonces mitigate, but cannot guarantee exactly-once delivery across network failures. Discourse chat permissions and length limits still apply.

License: MIT (see LICENSE; original copyright retained).
