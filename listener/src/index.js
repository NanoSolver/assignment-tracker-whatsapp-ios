import 'dotenv/config';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import pino from 'pino';
import qrcode from 'qrcode-terminal';
import makeWASocket, { DisconnectReason, fetchLatestWaWebVersion, useMultiFileAuthState } from '@whiskeysockets/baileys';
import { AssignmentStore } from './store.js';
import { createApp } from './api.js';
import { createExtractor } from './extract.js';
import { extractText, timestampISO } from './messages.js';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const targetJid = process.env.TARGET_GROUP_JID?.trim() || '';
const openRouterKey = process.env.OPENROUTER_API_KEY?.trim();
const apiKey = openRouterKey || process.env.GEMINI_API_KEY?.trim();
const provider = openRouterKey ? 'openrouter' : 'gemini';
const timeZone = process.env.TIME_ZONE?.trim() || 'Asia/Kolkata';
const port = Number(process.env.PORT || 3000);
if (targetJid && !/^\d+(?:-\d+)?@g\.us$/.test(targetJid)) throw new Error('TARGET_GROUP_JID must be a group JID ending in @g.us');
if (targetJid && !apiKey) throw new Error('Set OPENROUTER_API_KEY or GEMINI_API_KEY in listener/.env');
if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('Invalid PORT');
try { new Intl.DateTimeFormat('en-US', { timeZone }); } catch { throw new Error('Invalid TIME_ZONE'); }

const store = new AssignmentStore(path.join(root, 'assignments.json'));
const model = process.env.OPENROUTER_MODEL?.trim() || undefined;
const extract = apiKey ? createExtractor(apiKey, timeZone, provider, fetch, model) : null;
const app = createApp(store);
app.listen(port, '0.0.0.0', () => console.log(`HTTP server listening on 0.0.0.0:${port}`));

let queue = Promise.resolve();
const pending = new Set();
function enqueue(message) {
  if (!targetJid || message?.key?.remoteJid !== targetJid) return;
  const id = message.key.id;
  if (!id || store.hasProcessed(id) || pending.has(id)) return;
  const text = extractText(message.message);
  const sentAt = timestampISO(message.messageTimestamp);
  if (!text || !sentAt) return;
  pending.add(id);
  queue = queue.then(async () => {
    if (store.hasProcessed(id)) return;
    try {
      const details = await extract(text, sentAt);
      store.recordProcessed(id, details ? {
        id,
        ...details,
        messageTimestamp: sentAt,
        originalMessage: text,
        groupJid: targetJid
      } : null);
      if (details) console.log(`Assignment: ${details.course} — ${details.title} (${details.dueDateISO})`);
    } catch (error) {
      console.error(`Could not process message ${id}; it can be retried on a later upsert:`, error);
    }
  }).finally(() => pending.delete(id));
}

let reconnectTimer;
async function connect() {
  const { state, saveCreds } = await useMultiFileAuthState(path.join(root, 'auth_info'));
  const { version } = await fetchLatestWaWebVersion();
  const sock = makeWASocket({
    auth: state,
    version,
    logger: pino({ level: 'silent' }),
    markOnlineOnConnect: false,
    // Baileys 6 can crash on a rejected phone resend request during catch-up.
    maxMsgRetryCount: 0,
    syncFullHistory: true
  });
  sock.ev.on('creds.update', saveCreds);
  sock.ev.on('messages.upsert', ({ messages, type }) => {
    if (type !== 'notify' && type !== 'append') return;
    for (const message of messages) enqueue(message);
  });
  sock.ev.on('connection.update', ({ connection, qr, lastDisconnect }) => {
    if (qr) {
      console.log('Scan this QR in WhatsApp → Linked devices → Link a device:');
      qrcode.generate(qr, { small: true });
    }
    if (connection === 'open') {
      console.log('WhatsApp linked and connected.');
      if (!targetJid) {
        sock.groupFetchAllParticipating().then(groups => {
          console.log('Set TARGET_GROUP_JID to the exact JID of your class sub-group, then restart:');
          for (const group of Object.values(groups).sort((a, b) => a.subject.localeCompare(b.subject))) {
            console.log(`${group.subject} — ${group.id}${group.linkedParent ? ` (Community sub-group of ${group.linkedParent})` : ''}`);
          }
        }).catch(error => console.error('Could not list groups:', error));
      }
    }
    if (connection === 'close') {
      const code = lastDisconnect?.error?.output?.statusCode;
      console.warn('WhatsApp connection closed:', code ?? 'no status code', lastDisconnect?.error?.message ?? 'no error message');
      if (code === DisconnectReason.loggedOut) {
        console.error('WhatsApp logged out. Remove auth_info and link again.');
      } else {
        console.warn('WhatsApp disconnected; reconnecting in 5 seconds.');
        clearTimeout(reconnectTimer);
        reconnectTimer = setTimeout(() => connect().catch(error => console.error('Reconnect failed:', error)), 5000);
      }
    }
  });
}

connect().catch(error => { console.error('WhatsApp connection failed:', error); process.exitCode = 1; });
