// Points rules, the same as lib/logic/points.dart in the app.
// Money is int piastres (1 EGP = 100 piastres).
// - Earn 1 point per full 10 EGP actually paid online.
// - 100 points = 10 EGP off, used in blocks of 100.
// - Points can't take a share below 0.

export const POINTS_PER_BLOCK = 100;
export const BLOCK_VALUE = 1000; // 10 EGP in piastres
export const EARN_PER = 1000; // 1 point per 10 EGP

// Points earned for paying `piastres` online.
export function pointsEarned(piastres) {
  if (piastres <= 0) return 0;
  return Math.floor(piastres / EARN_PER);
}

// Discount in piastres for `points` (a multiple of 100).
export function discountFor(points) {
  return Math.floor(points / POINTS_PER_BLOCK) * BLOCK_VALUE;
}

// Most points that can be used on a share of `share` piastres with `balance` points.
export function redeemable(share, balance) {
  if (share <= 0 || balance <= 0) return 0;
  const blocks = Math.min(
    Math.floor(balance / POINTS_PER_BLOCK),
    Math.floor(share / BLOCK_VALUE),
  );
  return blocks * POINTS_PER_BLOCK;
}
