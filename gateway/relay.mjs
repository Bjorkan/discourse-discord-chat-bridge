export function relayEvent(type, message) {
  if (type === 'delete') return { type, channel_id: message.channelId, message_id: message.id };
  if (!message.guildId || !message.author || message.author.bot || message.webhookId || message.system) return null;
  return {
    type, channel_id: message.channelId, message_id: message.id,
    author: message.member?.displayName || message.author.globalName || message.author.username,
    content: message.content || '',
    attachments: [...message.attachments.values()].map(item => item.url),
    reply_to: message.reference?.channelId === message.channelId ? message.reference.messageId : null,
  };
}

export async function deliver(endpoint, secret, event, fetcher = fetch, sleep = ms => new Promise(resolve => setTimeout(resolve, ms))) {
  for (let attempt = 0; attempt < 6; attempt++) {
    let response;
    try {
      response = await fetcher(endpoint, {
        method: 'POST', redirect: 'error', signal: AbortSignal.timeout(20000),
        headers: { 'Content-Type': 'application/json', 'X-Discord-Bridge-Secret': secret },
        body: JSON.stringify(event),
      });
    } catch (error) {
      if (attempt === 5) throw new Error('Gateway delivery network failure');
      await sleep(1000 * 2 ** attempt);
      continue;
    }
    if (response.ok) return;
    if (response.status !== 429 && response.status < 500) throw new Error('Discourse HTTP ' + response.status);
    if (attempt === 5) throw new Error('Discourse retry limit exceeded');
    const retry = Number(response.headers.get('retry-after'));
    await sleep(Math.max(1000 * 2 ** attempt, Number.isFinite(retry) ? Math.min(retry * 1000, 120000) : 0));
  }
}
