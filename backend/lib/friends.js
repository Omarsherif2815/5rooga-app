// Friend requests (change #3). Both steps write someone else's data, so
// they run here with admin access instead of in the app:
// - request: writes friendRequests/{toUid}/{caller} and tells them.
// - accept:  checks the request exists, makes both people friends of each
//            other in one update, removes the request and tells the sender.
// - remove:  ends a friendship on both sides; with block it also stores
//            users/{caller}/blocked/{other} and drops requests both ways
//            (change #11).
// Declining, cancelling and unblocking only touch the caller's own data or
// a request, which the app may do itself.
import { HttpError } from './http.js';
import { deliver } from './notify.js';

const SAFE_ID = /^[A-Za-z0-9_-]{1,64}$/;

// Reads { [field]: uid } from the body, or throws 400.
export function readUid(body, field) {
  const uid = body[field];
  if (typeof uid !== 'string' || !SAFE_ID.test(uid)) {
    throw new HttpError(400, 'BAD_INPUT', `Send "${field}".`);
  }
  return uid;
}

// The first word of a name, as friends are shown in the app ("Friend" if none).
export const firstName = (name) => String(name ?? '').trim().split(/\s+/)[0] || 'Friend';

const read = async (database, path) => (await database.ref(path).get()).val();

// Sends a friend request from `uid` to `toUid`.
export async function sendRequest(database, push, uid, toUid, now = new Date()) {
  if (toUid === uid) throw new HttpError(400, 'BAD_INPUT', "You can't add yourself.");
  const to = await read(database, `users/${toUid}`);
  // Someone who blocked the caller (change #11) simply doesn't exist for them.
  if (!to || to.blocked?.[uid]) throw new HttpError(404, 'NOT_FOUND', 'No one has that username.');
  if (to.friends?.[uid]) throw new HttpError(409, 'ALREADY_FRIENDS', "You're already friends.");
  const me = await read(database, `users/${uid}`);
  if (me?.blocked?.[toUid]) throw new HttpError(409, 'BLOCKED', 'Unblock them first.');
  if (!me?.username) throw new HttpError(409, 'NO_USERNAME', 'Pick a username first.');

  const at = now.toISOString();
  await database.ref().update({
    [`friendRequests/${toUid}/${uid}`]: { name: me.name ?? '', username: me.username, at },
  });
  const entry = {
    event: 'friendRequest',
    title: 'Friend request',
    body: `${firstName(me.name)} sent you a friend request.`,
    route: '/friends',
    at,
  };
  const pushed = await deliver(database, push, [toUid], `friendRequest_${uid}`, entry);
  return { ok: true, pushed };
}

// `uid` accepts the request `fromUid` sent them.
export async function acceptRequest(database, push, uid, fromUid, now = new Date()) {
  const request = await read(database, `friendRequests/${uid}/${fromUid}`);
  if (!request) throw new HttpError(404, 'NOT_FOUND', 'This friend request is gone.');
  const me = (await read(database, `users/${uid}`)) ?? {};
  const them = (await read(database, `users/${fromUid}`)) ?? {};

  await database.ref().update({
    [`users/${uid}/friends/${fromUid}`]: { name: firstName(them.name ?? request.name) },
    [`users/${fromUid}/friends/${uid}`]: { name: firstName(me.name) },
    [`friendRequests/${uid}/${fromUid}`]: null,
  });
  const entry = {
    event: 'friendAccepted',
    title: 'Friend request accepted',
    body: `${firstName(me.name)} accepted your friend request.`,
    route: '/friends',
    at: now.toISOString(),
  };
  const pushed = await deliver(database, push, [fromUid], `friendAccepted_${uid}`, entry);
  return { ok: true, pushed };
}

// `uid` removes `otherUid` as a friend on both sides. With `block`, `uid`
// also blocks them: they can't find `uid` by username, send requests or
// invite `uid` to outings (the rules and sendRequest check blocked/).
export async function removeFriend(database, uid, otherUid, block = false) {
  if (otherUid === uid) throw new HttpError(400, 'BAD_INPUT', "You can't remove yourself.");
  const updates = {
    [`users/${uid}/friends/${otherUid}`]: null,
    [`users/${otherUid}/friends/${uid}`]: null,
  };
  if (block) {
    const them = await read(database, `users/${otherUid}`);
    if (!them) throw new HttpError(404, 'NOT_FOUND', 'No such person.');
    updates[`users/${uid}/blocked/${otherUid}`] = {
      name: firstName(them.name),
      username: them.username ?? '',
    };
    updates[`friendRequests/${uid}/${otherUid}`] = null;
    updates[`friendRequests/${otherUid}/${uid}`] = null;
  }
  await database.ref().update(updates);
  return { ok: true };
}
