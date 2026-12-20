// initAdmin() is called twice in one probe run (the admin layer, then the
// custom-token login). A second initializeApp with a Credential throws
//   app/invalid-app-options: Firebase app named "[DEFAULT]" already exists …
// which is exactly how the first rules-layer run failed. This guards it.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const source = readFileSync(new URL('./lib.mjs', import.meta.url), 'utf8');

assert.match(source, /getApps\(\)\[0\]/, 'initAdmin must reuse an existing app');
assert.match(
  source,
  /if \(existing\)/,
  'initAdmin must return early when an app already exists',
);
// initializeApp() appears in both branches (service account / default
// credentials), and every call must sit AFTER the reuse check.
const reuseIndex = source.indexOf('getApps()[0]');
assert.ok(reuseIndex > -1, 'the reuse check is missing');
let from = 0;
let seen = 0;
for (;;) {
  const at = source.indexOf('initializeApp(', from);
  if (at === -1) break;
  assert.ok(at > reuseIndex, 'an initializeApp() call sits before the reuse check');
  seen += 1;
  from = at + 1;
}
assert.ok(seen >= 1, 'no initializeApp() call found at all');

console.log('PASS — initAdmin reuses the existing Firebase app (no invalid-app-options).');
