import { test } from 'node:test';
import assert from 'node:assert/strict';
import { pointsEarned, discountFor, redeemable } from '../lib/points.js';

const egp = (n) => n * 100;

test('paying 760 EGP earns 76 points', () => {
  assert.equal(pointsEarned(egp(760)), 76);
});

test('only full 10 EGP count, and nothing paid earns nothing', () => {
  assert.equal(pointsEarned(egp(19) + 99), 1);
  assert.equal(pointsEarned(egp(9)), 0);
  assert.equal(pointsEarned(0), 0);
});

test('200 points give 20 EGP off', () => {
  assert.equal(discountFor(200), egp(20));
  assert.equal(discountFor(0), 0);
});

test('redeemable is limited by the balance, in blocks of 100', () => {
  assert.equal(redeemable(egp(780), 240), 200);
  assert.equal(redeemable(egp(780), 99), 0);
});

test('redeemable never takes a share below 0', () => {
  assert.equal(redeemable(egp(25), 1000), 200);
  assert.equal(redeemable(0, 1000), 0);
});

test('reference: share 780 EGP, balance 240, use 200 → pay 760, earn 76, balance 116', () => {
  const share = egp(780);
  const balance = 240;
  const used = redeemable(share, balance);
  const paid = share - discountFor(used);
  const earned = pointsEarned(paid);
  assert.equal(used, 200);
  assert.equal(paid, egp(760));
  assert.equal(earned, 76);
  assert.equal(balance - used + earned, 116);
});
