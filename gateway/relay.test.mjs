import test from 'node:test';
import assert from 'node:assert/strict';
import { relayEvent, deliver } from './relay.mjs';

const message = { id: '123', channelId: '456', guildId: '789', author: {username: 'Alice'}, content: 'hello',
  attachments: new Map([['1', {url: 'https://cdn.discordapp.com/example'}]]),
  reference: { channelId: '456', messageId: '321' } };
test('serializes messages and same-channel replies without numeric ID conversion', () => {
  assert.deepEqual(relayEvent('create', message), {type:'create', channel_id:'456', message_id:'123', author:'Alice',
    content:'hello', attachments:['https://cdn.discordapp.com/example'], reply_to:'321'});
});
test('ignores bots and webhooks', () => {
  assert.equal(relayEvent('create', {...message, author:{bot:true}}), null);
  assert.equal(relayEvent('update', {...message, webhookId:'99'}), null);
});
test('deletion works with uncached partial messages', () => {
  assert.deepEqual(relayEvent('delete', {id:'123',channelId:'456'}), {type:'delete',message_id:'123',channel_id:'456'});
});
test('retries temporary errors and authenticates each request', async () => {
  let calls = 0;
  await deliver('https://example.org', 'secret', {type:'delete'}, async (_url, opts) => {
    assert.equal(opts.headers['X-Discord-Bridge-Secret'], 'secret');
    assert.equal(opts.redirect, 'error');
    return new Response(null, {status: ++calls === 1 ? 503 : 200});
  }, async () => {});
  assert.equal(calls, 2);
});
test('does not retry forbidden requests', async () => {
  let calls = 0;
  await assert.rejects(deliver('https://example.org', 'secret', {}, async () => {
    calls++; return new Response(null, {status:403});
  }, async () => {}), /403/);
  assert.equal(calls, 1);
});
