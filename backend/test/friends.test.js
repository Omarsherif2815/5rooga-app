import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readUid, sendRequest, acceptRequest, removeFriend, firstName } from '../lib/friends.js';
import { fakeDb } from './fakeDb.js';

const now = new Date('2026-11-13T18:00:00Z');

function db(extra = {}) {
  return fakeDb({
    users: {
      you: { name: 'Youssef Adel', username: 'youssef', role: 'member' },
      sara: { name: 'Sara Ali', username: 'sara', role: 'member', fcmTokens: { t1: true } },
    },
    ...extra,
  });
}

// A push fake that says every phone got it.
const push = {
  sent: [],
  async sendEachForMulticast(m) {
    this.sent.push(m);
    return { successCount: m.tokens.length, responses: m.tokens.map(() => ({ success: true })) };
  },
};

test('readUid needs a safe id', () => {
  assert.equal(readUid({ toUid: 'sara' }, 'toUid'), 'sara');
  assert.throws(() => readUid({}, 'toUid'), { status: 400 });
  assert.throws(() => readUid({ toUid: 'a/b' }, 'toUid'), { status: 400 });
});

test('firstName takes the first word', () => {
  assert.equal(firstName('Sara Ali'), 'Sara');
  assert.equal(firstName(''), 'Friend');
});

test('a request is written, put in the inbox and pushed', async () => {
  const database = db();
  push.sent = [];
  const result = await sendRequest(database, push, 'you', 'sara', now);
  assert.deepEqual(result, { ok: true, pushed: 1 });
  assert.deepEqual(database.root.friendRequests.sara.you, {
    name: 'Youssef Adel',
    username: 'youssef',
    at: now.toISOString(),
  });
  const entry = database.root.notifications.sara.friendRequest_you;
  assert.equal(entry.body, 'Youssef sent you a friend request.');
  assert.equal(push.sent[0].data.outingId, '');
});

test('no request to yourself, a stranger, a friend or someone who blocked you', async () => {
  await assert.rejects(sendRequest(db(), null, 'you', 'you'), { status: 400 });
  await assert.rejects(sendRequest(db(), null, 'you', 'nobody'), { status: 404 });
  const friends = db();
  friends.root.users.sara.friends = { you: { name: 'Youssef' } };
  await assert.rejects(sendRequest(friends, null, 'you', 'sara'), { status: 409 });
  const blocked = db();
  blocked.root.users.sara.blocked = { you: true };
  await assert.rejects(sendRequest(blocked, null, 'you', 'sara'), { status: 404 });
});

test('accepting makes both friends, removes the request and tells the sender', async () => {
  const database = db({ friendRequests: { you: { sara: { name: 'Sara Ali', username: 'sara' } } } });
  const result = await acceptRequest(database, null, 'you', 'sara', now);
  assert.deepEqual(result, { ok: true, pushed: 0 });
  assert.deepEqual(database.root.users.you.friends, { sara: { name: 'Sara' } });
  assert.deepEqual(database.root.users.sara.friends, { you: { name: 'Youssef' } });
  assert.equal(database.root.friendRequests.you.sara, undefined);
  assert.equal(
    database.root.notifications.sara.friendAccepted_you.body,
    'Youssef accepted your friend request.',
  );
});

test('accepting a request that does not exist is refused', async () => {
  await assert.rejects(acceptRequest(db(), null, 'you', 'sara'), { status: 404 });
});

test('no request to someone you blocked', async () => {
  const database = db();
  database.root.users.you.blocked = { sara: { name: 'Sara', username: 'sara' } };
  await assert.rejects(sendRequest(database, null, 'you', 'sara'), { status: 409 });
});

test('removing a friend removes it on both sides', async () => {
  const database = db();
  database.root.users.you.friends = { sara: { name: 'Sara' } };
  database.root.users.sara.friends = { you: { name: 'Youssef' } };
  assert.deepEqual(await removeFriend(database, 'you', 'sara'), { ok: true });
  assert.deepEqual(database.root.users.you.friends, {});
  assert.deepEqual(database.root.users.sara.friends, {});
  assert.equal(database.root.users.you.blocked, undefined);
  await assert.rejects(removeFriend(database, 'you', 'you'), { status: 400 });
});

test('blocking also unfriends, stores the block and drops requests', async () => {
  const database = db({ friendRequests: { you: { sara: { name: 'Sara Ali' } } } });
  database.root.users.you.friends = { sara: { name: 'Sara' } };
  database.root.users.sara.friends = { you: { name: 'Youssef' } };
  await removeFriend(database, 'you', 'sara', true);
  assert.deepEqual(database.root.users.you.blocked, { sara: { name: 'Sara', username: 'sara' } });
  assert.deepEqual(database.root.users.sara.friends, {});
  assert.deepEqual(database.root.friendRequests.you, {});
  await assert.rejects(removeFriend(database, 'you', 'nobody', true), { status: 404 });
});
