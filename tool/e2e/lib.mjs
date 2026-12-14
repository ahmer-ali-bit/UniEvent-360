// Shared helpers for the live probe: service-account init, a result table, and
// the Dart-equivalent parsers (re-exported from parsers.mjs so they stay free
// of Firebase imports and can be unit-tested with plain node).
import { readFileSync, writeFileSync } from 'node:fs';
import { applicationDefault, cert, getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';

export {
  asMap,
  asTimestamp,
  fInt,
  fStr,
  fStrOrNull,
  isType,
  parseDaily,
  parseEvent,
  parseUser,
} from './parsers.mjs';

/** Reads the service-account JSON from GOOGLE_APPLICATION_CREDENTIALS or
 *  FIREBASE_SERVICE_ACCOUNT (the JSON itself, used by GitHub Actions). */
export function readServiceAccount() {
  const inline = process.env.FIREBASE_SERVICE_ACCOUNT;
  if (inline && inline.trim().startsWith('{')) return JSON.parse(inline);
  const path = process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (path) return JSON.parse(readFileSync(path, 'utf8'));
  return null;
}

export function initAdmin() {
  // Called by both the admin layer and the custom-token login. A second
  // initializeApp with a Credential throws app/invalid-app-options
  // ("Firebase app named [DEFAULT] already exists"), so reuse the app when the
  // SDK already has one.
  const existing = getApps()[0];
  if (existing) {
    return {
      app: existing,
      db: getFirestore(existing),
      auth: getAuth(existing),
      projectId: existing.options.projectId,
    };
  }
  const sa = readServiceAccount();
  const app = sa
    ? initializeApp({ credential: cert(sa), projectId: sa.project_id })
    : initializeApp({ credential: applicationDefault() });
  return { app, db: getFirestore(app), auth: getAuth(app), projectId: app.options.projectId };
}

/** Runs one named check. Never throws; records the Dart-style error text. */
export async function check(items, name, fn) {
  const started = Date.now();
  try {
    const detail = await fn();
    items.push({ name, ok: true, ms: Date.now() - started, detail: detail ?? '' });
  } catch (e) {
    const kind = e?.code ? `firebase:${e.code}` : 'dart-level';
    items.push({
      name,
      ok: false,
      ms: Date.now() - started,
      detail: `${kind} — ${e?.message ?? String(e)}`,
      fix:
        (e?.message ?? '').match(/https:\/\/console\.firebase\.google\.com\/\S+/)?.[0] ?? '',
    });
  }
}

/** Count that tolerates a missing collection (an empty count is not an error). */
export async function countOf(q) {
  const s = await q.count().get();
  return s.data().count;
}

export function printTable(items, title) {
  if (title) console.log(`\n===== ${title} =====`);
  const width = Math.max(...items.map((i) => i.name.length), 10);
  for (const i of items) {
    console.log(
      `${i.ok ? 'PASS' : 'FAIL'}  ${i.name.padEnd(width)}  ${String(i.ms).padStart(5)}ms  ${i.detail}`,
    );
    if (!i.ok && i.fix) console.log(`${' '.repeat(width + 9)}fix: ${i.fix}`);
  }
  const failed = items.filter((i) => !i.ok);
  console.log(`\n${items.length - failed.length} passed, ${failed.length} failed`);
  return failed.length;
}

export function writeJson(path, data) {
  if (!path) return;
  writeFileSync(path, JSON.stringify(data, null, 2));
}
