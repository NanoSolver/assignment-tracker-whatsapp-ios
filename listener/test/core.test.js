import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { AssignmentStore } from '../src/store.js';
import { createApp } from '../src/api.js';
import { extractText, timestampISO } from '../src/messages.js';
import { createExtractor } from '../src/extract.js';

test('text and captions are extracted from normal and wrapped messages', () => {
  assert.equal(extractText({ conversation: '  Submit lab Friday  ' }), 'Submit lab Friday');
  assert.equal(extractText({ ephemeralMessage: { message: { imageMessage: { caption: 'Project due tomorrow' } } } }), 'Project due tomorrow');
  assert.equal(extractText({ audioMessage: {} }), '');
});

test('message timestamps use WhatsApp seconds', () => {
  assert.equal(timestampISO(1_700_000_000), '2023-11-14T22:13:20.000Z');
  assert.equal(timestampISO({ toNumber: () => 1_700_000_000 }), '2023-11-14T22:13:20.000Z');
  assert.equal(timestampISO(null), null);
});

test('OpenRouter uses Gemini with a strict schema and parses the deadline', async () => {
  let requestBody;
  const request = async (_url, options) => {
    requestBody = JSON.parse(options.body);
    return { ok: true, json: async () => ({ choices: [{ message: { content: JSON.stringify({
      isAssignment: true, title: ' Lab report ', course: 'Physics',
      dueDateISO: '2026-12-13T23:59:00+05:30', notes: 'Submit online'
    }) } }] }) };
  };
  const extract = createExtractor('test-key', 'Asia/Kolkata', 'openrouter', request);
  const assignment = await extract('Lab report due tomorrow', '2026-12-12T10:00:00Z');
  assert.equal(requestBody.model, 'google/gemini-2.5-flash-lite');
  assert.equal(requestBody.response_format.type, 'json_schema');
  assert.equal(requestBody.response_format.json_schema.strict, true);
  assert.equal(assignment.title, 'Lab report');
  assert.equal(assignment.dueDateISO, '2026-12-13T18:29:00.000Z');
});

test('processed IDs and sync state persist across restarts', () => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'assignment-listener-'));
  try {
    const file = path.join(directory, 'assignments.json');
    const store = new AssignmentStore(file);
    store.recordProcessed('non-assignment');
    store.recordProcessed('assignment-1', {
      id: 'assignment-1', title: 'Lab report', dueDateISO: '2026-12-12T18:00:00.000Z'
    });
    const reloaded = new AssignmentStore(file);
    assert.equal(reloaded.hasProcessed('non-assignment'), true);
    assert.equal(reloaded.list().length, 1);
    assert.equal(reloaded.list()[0].synced, false);
    assert.equal(reloaded.markSynced('assignment-1'), true);
    assert.equal(reloaded.markSynced('missing'), false);
    assert.equal(new AssignmentStore(file).list()[0].synced, true);
  } finally {
    fs.rmSync(directory, { recursive: true, force: true });
  }
});

test('HTTP routes list assignments and acknowledge sync idempotently', async () => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'assignment-api-'));
  const store = new AssignmentStore(path.join(directory, 'assignments.json'));
  store.recordProcessed('message-1', {
    id: 'message-1', title: 'Quiz', dueDateISO: '2026-12-12T18:00:00.000Z'
  });
  const server = createApp(store).listen(0, '127.0.0.1');
  try {
    await new Promise(resolve => server.once('listening', resolve));
    const address = server.address();
    const url = `http://127.0.0.1:${address.port}`;
    const list = await fetch(`${url}/assignments`);
    assert.equal(list.status, 200);
    assert.equal((await list.json())[0].synced, false);
    for (let i = 0; i < 2; i += 1) {
      const acknowledged = await fetch(`${url}/assignments/message-1/synced`, { method: 'POST' });
      assert.equal(acknowledged.status, 200);
    }
    const missing = await fetch(`${url}/assignments/unknown/synced`, { method: 'POST' });
    assert.equal(missing.status, 404);
    assert.equal(new AssignmentStore(path.join(directory, 'assignments.json')).list()[0].synced, true);
  } finally {
    await new Promise(resolve => server.close(resolve));
    fs.rmSync(directory, { recursive: true, force: true });
  }
});
