// Catches the mistake that made the first real probe run fail:
//   "Value for argument \"value\" is not a valid Firestore document. Detected an
//    object of type \"Timestamp\" that doesn't match the expected instance.
//    Please ensure that the Firestore types you are using are from the same
//    NPM package."
//
// The Admin SDK and the client SDK each ship their own Timestamp class. Passing
// the client one to admin queries fails at runtime, in CI, long after the code
// looked fine. This test asserts the probe's admin layer uses the admin class.
//
//   node tool/e2e/probe_imports.test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { Timestamp as AdminTimestamp } from 'firebase-admin/firestore';
import { Timestamp as ClientTimestamp } from 'firebase/firestore';

const source = readFileSync(new URL('./probe.mjs', import.meta.url), 'utf8');

// The two classes must really be different, otherwise this guard is pointless.
assert.notEqual(AdminTimestamp, ClientTimestamp, 'the two Timestamp classes are the same — update this guard');

// Split the file at the client-probe function; the admin layer is everything
// before it.
const clientStart = source.indexOf('async function clientProbe(');
assert.ok(clientStart > 0, 'clientProbe not found');
const adminLayer = source.slice(0, clientStart);
const clientLayer = source.slice(clientStart);

const adminTimestampUses = adminLayer.match(/Timestamp\.fromMillis\(/g) ?? [];
const adminAliasedUses = adminLayer.match(/AdminTimestamp\.fromMillis\(/g) ?? [];

assert.ok(adminAliasedUses.length > 0, 'the admin layer no longer uses AdminTimestamp at all');
assert.equal(
  adminTimestampUses.length,
  adminAliasedUses.length,
  `the admin layer calls the bare Timestamp ${adminTimestampUses.length - adminAliasedUses.length} time(s); it must only use AdminTimestamp`,
);

// The client layer must keep using the client Timestamp.
assert.ok(
  /Timestamp\.fromMillis\(/.test(clientLayer),
  'the client layer stopped using the client Timestamp',
);

console.log('PASS — the admin layer uses firebase-admin Timestamp, the client layer uses firebase/firestore.');
