import { createHash } from 'node:crypto';
import { extractText, timestampISO, unwrapMessage } from './messages.js';

export function parseExport(raw, order, zone) {
  const fmt = new Intl.DateTimeFormat('en-GB', { timeZone: zone, timeZoneName: 'longOffset' });
  const rows = [];
  let current;
  for (const line of raw.replace(/[\u200e\u200f\ufeff]/g, '').split(/\r?\n/)) {
    const m = line.match(/^\[?(\d{1,2})[/.:-](\d{1,2})[/.:-](\d{2,4}),?\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([ap]m)?\]?\s+(?:-\s+)?(.*)$/i);
    if (!m) { if (current) current.text += '\n' + line; continue; }
    current = null;
    const [,a,b,y,h,min,s,ampm,body] = m;
    const split = body.indexOf(': ');
    if (split < 1) continue;
    const [day,month] = order === 'MDY' ? [+b,+a] : [+a,+b];
    const hour = ampm ? +h % 12 + (/p/i.test(ampm) ? 12 : 0) : +h;
    const date = new Date(Date.UTC(y.length === 2 ? 2000 + +y : +y, month-1, day, hour, +min, +(s || 0)));
    if (date.getUTCDate() !== day || date.getUTCMonth() !== month-1 || hour > 23 || +min > 59 || +(s || 0)>59) throw Error('Invalid date. Check the date order.');
    const offset = d => fmt.formatToParts(d).find(p => p.type === 'timeZoneName').value.slice(3) || 'Z';
    const local = date.toISOString().slice(0,-1);
    const at = new Date(local + offset(new Date(local + offset(date)))).toISOString();
    current = { at, name: body.slice(0,split), text: body.slice(split+2) };
    rows.push(current);
  }
  return rows.filter(r => r.text.trim() && !/^(?:<.*(?:omitted|attached).*?>|.* omitted)$/i.test(r.text.trim()));
}

export function tracker(store, initial, extract, zone, notify) {
  const state = store.state;
  state.selected ??= initial ? [initial] : [];
  state.teachers ??= {};
  state.senders ??= {};
  const groups = new Map();
  const pending = new Set();
  let queue = Promise.resolve(), failed = 0;
  const enabled = id => state.selected.includes(id);
  function enqueue(group, { id, text, at, sender, name, quote }) {
    if (!enabled(group) || !id || !text || !at || !sender) return;
    const key = group + '|' + sender;
    if (!state.senders[key]) { state.senders[key] = name || sender; store.save(); }
    const uid = group + '|' + id;
    if (pending.has(uid) || store.hasProcessed(uid) || store.hasProcessed(id)) return;
    pending.add(uid);
    queue = queue.then(async () => {
      if (!enabled(group)) return;
      const teacher = state.teachers[key];
      const candidates = store.list().filter(a => a.groupJid === group && a.teacher === teacher && teacher && a.messageTimestamp <= at)
        .sort((a,b) => b.messageTimestamp.localeCompare(a.messageTimestamp));
      const quoted = candidates.find(a => quote && a.history?.some(e => e.id === quote));
      const context = (quoted ? [quoted] : candidates.slice(0,20)).map(a => ({ id:a.id, title:a.title, course:a.course, due:a.dueDateISO, quoted:a===quoted }));
      const result = await extract(text, at, context);
      if (!enabled(group) || teacher !== state.teachers[key]) return;
      if (!result) return store.recordProcessed(uid);
      const { replacesId, ...details } = result;
      const old = context.some(c => c.id === replacesId) && candidates.find(a => a.id === replacesId);
      const entry = { id, at, sender:key, by:teacher || name || 'Unknown sender', due:details.dueDateISO, text };
      const history = [...(old?.history || []), entry].sort((a,b) => a.at.localeCompare(b.at));
      const latest = history.at(-1);
      const assignment = {
        ...details, id:old?.id || createHash('sha256').update(uid).digest('hex'),
        title:old?.title || details.title, course:old?.course || details.course,
        groupJid:group, chat:groups.get(group)?.name || group, teacher, history,
        messageTimestamp:latest.at, originalMessage:latest.text, dueDateISO:latest.due,
        notes:old && latest !== entry ? old.notes : details.notes
      };
      store.recordProcessed(uid, assignment);
      if (notify && latest === entry && Date.parse(assignment.dueDateISO) > Date.now()) {
        void notify(!!old).catch(() => console.warn('Alert delivery failed'));
      }
    }).catch(error => { failed++; console.warn('Extraction failed:', error.name, error.message.match(/failed \(\d+\)/)?.[0] || 'check provider'); })
      .finally(() => pending.delete(uid));
  }
  return {
    groups, enabled, idle: () => queue,
    status: () => ({ groups:[...groups.values()], selected:state.selected, teachers:state.teachers, senders:state.senders, pending:pending.size, failed, zone }),
    select(ids) {
      if (ids?.length && !extract) throw Error('Configure an API key and restart the listener first.');
      if (!Array.isArray(ids) || !ids.every(id => groups.has(id) || enabled(id))) throw Error('Unknown group');
      state.selected = [...new Set(ids)];
      store.save();
    },
    teacher(key, value) {
      if (!Object.hasOwn(state.senders,key) || typeof value !== 'string') throw Error('Unknown sender');
      const label = value.trim().slice(0,80);
      if (label) state.teachers[key] = label;
      else delete state.teachers[key];
      for (const a of store.list()) {
        if (a.history?.at(-1)?.sender === key) a.teacher = label || undefined;
      }
      store.save();
    },
    receive(messages) {
      for (const m of [...messages].sort((a,b) => Number(a.messageTimestamp)-Number(b.messageTimestamp))) {
        const g = m.key?.remoteJid;
        if (!enabled(g)) continue;
        const body = unwrapMessage(m.message);
        enqueue(g, { id:m.key.id, sender:m.key.participant || m.participant || (m.key.fromMe ? 'self' : undefined),
          name:m.pushName, at:timestampISO(m.messageTimestamp), text:extractText(body),
          quote:Object.values(body || {}).find(x => x?.contextInfo)?.contextInfo.stanzaId });
      }
    },
    importChat(group, raw, order, start, confirm) {
      if (!enabled(group) || typeof raw !== 'string' || !/^\d{4}-\d\d-\d\d$/.test(start)) throw Error('Choose an enabled chat and start date.');
      const rows = parseExport(raw,order,zone).filter(r => r.at >= start+'T00:00:00.000Z').sort((a,b)=>a.at.localeCompare(b.at));
      if (!rows.length) throw Error('No matching messages. Check the date range and export format.');
      for (const row of rows) {
        const sender = 'export:' + row.name;
        state.senders[group+'|'+sender] = row.name;
        if (confirm === true) enqueue(group, { ...row, sender, id:createHash('sha256').update(JSON.stringify(row)).digest('hex') });
      }
      store.save();
      return rows.length;
    }
  };
}
