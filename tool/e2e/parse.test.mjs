// Guards the probe's Dart-equivalent parsers against the app's real
// tolerances (lib/data/models/model_utils.dart). If `Fx` changes, this fails
// before CI trusts a probe result. Runs with plain node — no Firebase needed.
//
//   node tool/e2e/parse.test.mjs
import assert from 'node:assert/strict';
import {
  asMap,
  asTimestamp,
  fInt,
  fStr,
  fStrOrNull,
  parseDaily,
  parseEvent,
  parseUser,
} from './parsers.mjs';

// ── Fx.integer ───────────────────────────────────────────────────────────
assert.equal(fInt(5), 5);
assert.equal(fInt(5.7), 5);
assert.equal(fInt('12'), 12);
assert.equal(fInt('abc'), 0);
assert.equal(fInt(null), 0);
assert.equal(fInt(undefined, 7), 7);
assert.equal(fInt(true), 0, 'Dart: bool is not num, so the fallback wins');

// ── Fx.str / Fx.strOrNull ────────────────────────────────────────────────
assert.equal(fStr('x'), 'x');
assert.equal(fStr(null), '');
assert.equal(fStr(null, 'fb'), 'fb');
assert.equal(fStr(42), '42');
assert.equal(fStrOrNull(''), null);
assert.equal(fStrOrNull('a'), 'a');

// ── Fx.map never throws; the app only throws on a *typed* cast ───────────
assert.deepEqual(asMap(null, 'x'), {});
assert.deepEqual(asMap({ a: 1 }, 'x'), { a: 1 });
assert.throws(() => asMap([1, 2], 'events/e1.counters'), /not a subtype of type 'Map/);
assert.throws(() => asMap('str', 'events/e1.counters'), /not a subtype of type 'Map/);

// ── Timestamps ───────────────────────────────────────────────────────────
const ts = { toDate: () => new Date(1000) };
assert.equal(asTimestamp(ts, 'x').getTime(), 1000);
assert.equal(asTimestamp(null, 'x'), null);
assert.throws(() => asTimestamp(null, 'events/e1.startAt', { required: true }), /Null.*Timestamp/);
assert.throws(() => asTimestamp(7, 'events/e1'), /not a subtype of type 'Timestamp'/);

// ── Real-shaped docs parse ───────────────────────────────────────────────
const e = parseEvent('ev1', {
  status: 'approved',
  organizerId: 'o1',
  startAt: ts,
  endAt: null,
  counters: { bookings: 3, scanned: '9', ratingSum: 10, ratingCount: 2 },
});
assert.equal(e.counters.bookings, 3);
assert.equal(e.counters.scanned, 9, 'string digits are tolerated like Fx.integer');
assert.equal(e.counters.ratingSum, 10);

assert.throws(() => parseEvent('ev2', { counters: [1, 2], startAt: ts }), /not a subtype of type 'Map/);

const u = parseUser('u1', { role: 'admin', isActive: false, eventsAttended: '4', createdAt: ts });
assert.equal(u.role, 'admin');
assert.equal(u.isActive, false);
assert.equal(u.eventsAttended, 4);

const d = parseDaily('daily_20260101', { revenueCash: 450 });
assert.equal(d.date, '20260101', 'date falls back to the doc id like DailyStats.fromMap');
assert.equal(d.revenueCash, 450);

console.log('PASS — probe parsers mirror the app (Fx) tolerances.');
