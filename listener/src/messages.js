export function unwrapMessage(message) {
  let current = message;
  for (let i = 0; i < 5 && current; i += 1) {
    current = current.ephemeralMessage?.message
      ?? current.viewOnceMessage?.message
      ?? current.viewOnceMessageV2?.message
      ?? current.documentWithCaptionMessage?.message
      ?? current;
    if (!current.ephemeralMessage && !current.viewOnceMessage && !current.viewOnceMessageV2 && !current.documentWithCaptionMessage) break;
  }
  return current;
}

export function extractText(message) {
  const content = unwrapMessage(message);
  return content?.conversation?.trim()
    || content?.extendedTextMessage?.text?.trim()
    || content?.imageMessage?.caption?.trim()
    || content?.videoMessage?.caption?.trim()
    || content?.documentMessage?.caption?.trim()
    || '';
}

export function timestampISO(value) {
  const seconds = typeof value === 'number' ? value
    : typeof value === 'string' ? Number(value)
      : typeof value?.toNumber === 'function' ? value.toNumber()
        : Number(value?.low);
  if (!Number.isFinite(seconds) || seconds <= 0) return null;
  const date = new Date(seconds * 1000);
  return Number.isFinite(date.getTime()) ? date.toISOString() : null;
}
