import { Client, GatewayIntentBits, Partials, Events } from 'discord.js';
import { relayEvent, deliver } from './relay.mjs';

const { DISCORD_BOT_TOKEN, DISCOURSE_URL, BRIDGE_SECRET, DISCORD_CHANNEL_IDS } = process.env;
if (!DISCORD_BOT_TOKEN || !DISCOURSE_URL || !BRIDGE_SECRET || BRIDGE_SECRET.length < 32 || !DISCORD_CHANNEL_IDS) {
  throw new Error('Missing gateway environment variables (BRIDGE_SECRET must be at least 32 characters)');
}
const endpoint = new URL(DISCOURSE_URL.replace(/\/$/, '') + '/discord-bridge/events');
if (endpoint.protocol !== 'https:' || endpoint.username || endpoint.password || endpoint.search || endpoint.hash) {
  throw new Error('DISCOURSE_URL must be an HTTPS site URL without credentials, query or fragment');
}
const channels = new Set(DISCORD_CHANNEL_IDS.split(',').map(id => id.trim()));
if ([...channels].some(id => !/^[1-9]\d{0,19}$/.test(id))) throw new Error('Invalid channel ID');
const client = new Client({
  intents: [GatewayIntentBits.Guilds, GatewayIntentBits.GuildMessages, GatewayIntentBits.MessageContent],
  partials: [Partials.Message, Partials.Channel],
});
const queues = new Map();
function enqueue(type, message) {
  if (!channels.has(message.channelId)) return;
  const key = message.channelId;
  const task = (queues.get(key) || Promise.resolve()).then(async () => {
    let source = message;
    if (type !== 'delete' && message.partial) {
      try { source = await message.fetch(); }
      catch (error) { if (error.code === 10008) return; throw error; }
    }
    const event = relayEvent(type, source);
    if (event) await deliver(endpoint, BRIDGE_SECRET, event);
  }).catch(error => console.error('Bridge event failed:', error.name, error.code || '', error.message?.slice(0, 100)));
  queues.set(key, task);
  void task.finally(() => { if (queues.get(key) === task) queues.delete(key); });
}
client.on(Events.MessageCreate, message => enqueue('create', message));
client.on(Events.MessageUpdate, (_old, message) => enqueue('update', message));
client.on(Events.MessageDelete, message => enqueue('delete', message));
client.on(Events.MessageBulkDelete, messages => { for (const message of messages.values()) enqueue('delete', message); });
client.once(Events.ClientReady, () => console.log('Discord chat bridge gateway ready'));
client.on(Events.Error, error => console.error('Discord gateway error:', error.name));
for (const signal of ['SIGINT', 'SIGTERM']) process.once(signal, () => { client.destroy(); process.exit(0); });
await client.login(DISCORD_BOT_TOKEN);
