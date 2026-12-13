// Shared helpers: service-account auth, Dart-equivalent value parsing, and a
// result table that mirrors what the Flutter app would show.
//
// Why this exists: every Supabase/Firestore error the app shows as
// "unknown — Something went wrong" is a Dart-level throw (cast/type error) or
// a FirebaseException that the app's ErrorMapper can map. The mapped codes are
// permission-denied, failed-precondition, resource-exhausted, unavailable…
// A raw `unknown` therefore means a Dart error, most likely a parse/`fromMap`
// failure on real data. These helpers reproduce the app's parsing exactly
// (lib/data/models/model_utils.dart `Fx`) so CI can name the offending doc.
import { readFileSync, writeFileSync } from 'node:fs';
import { applicationDefault, cert, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';

/** Same tolerances as `Fx.integer` in lib/data/models/model_utils.dart. */
export function fInt(v, fallback = 0) {
  if (typeof v === 'number' && Number.isInteger(v)) return v;
  if (typeof v === 'number') return Math.trunc(v);
  if (typeof v === 'string') {
    const n = Number.parseInt(v, 10);
    return Number.isNaN(n) ? fallback : n;
  }
  return fallback;
}

/** Same tolerances as `Fx.str`. */
export function fStr(v, fallback = '') {
  if (typeof v === 'string') return v;
  if (v == null) return fallback;
  return String(v);
}

export function fStrOrNull(v) {
  return typeof v === 'string' && v.length > 0 ? v : null;
}

/** Throws the way Dart would when a field the app reads as a Map is not one. */
export function asMap(v, where) {
  if (v == null) return {};
  if (typeof v === 'object' && !Array.isArray(v) && !(v instanceof Date)) {
    // Firestore Timestamp has toDate(); a plain map does not.
    if (typeof v.toDate === 'function') return {};
    return v;
  }
  throw new Error(`type '${v?.constructor?.name ?? typeof v}' is not a subtype of type 'Map<String, dynamic>' — ${where}`);
}

/** Throws the way Dart would when a Timestamp field is not a timestamp. */
export function asTimestamp(v, where, { required = false } = {}) {
  if (v == null) {
    if (required) throw new Error(`type 'Null' is not a subtype of type 'Timestamp' — ${where}`);
    return null;
  }
  if (v instanceof Date) return v;
  if (typeof v.toDate === 'function') return v.toDate();
  throw new Error(`type '${v?.constructor?.name ?? typeof v}' is not a subtype of type 'Timestamp' — ${where}`);
}

/** Parses one `users/{uid}` doc exactly like `UserModel.fromMap`. */
export function parseUser(id, m) {
  return {
    uid: id,
    role: fStrOrNull(m.role),
    isActive: typeof m.isActive === 'boolean' ? m.isActive : true,
    eventsAttended: fInt(m.eventsAttended),
    lastLoginAt: asTimestamp(m.lastLoginAt, `users/${id}.lastLoginAt`),
    createdAt: asTimestamp(m.createdAt, `users/${id}.createdAt`),
    managerId: fStrOrNull(m.managerId),
    departmentCode: fStrOrNull(m.departmentCode),
  };
}

/** Parses one event doc exactly like `EventModel.fromMap` (the fields the
 *  analytics screens read). */
export function parseEvent(id, m) {
  const c = asMap(m.counters, `events/${id}.counters`);
  return {
    id,
    status: fStrOrNull(m.status),
    organizerId: fStr(m.organizerId),
    startAt: asTimestamp(m.startAt, `events/${id}.startAt`, { required: true }),
    endAt: asTimestamp(m.endAt, `events/${id}.endAt`),
    level: fStrOrNull(m.level),
    category: fStrOrNull(m.category),
    departmentCode: fStrOrNull(m.departmentCode),
    counters: {
      bookings: fInt(c.bookings),
      scanned: fInt(c.scanned),
      ratingSum: fInt(c.ratingSum),
      ratingCount: fInt(c.ratingCount),
    },
  };
}

/** Parses one `stats/*` doc exactly like `DailyStats.fromMap`. */
export function parseDaily(id, m) {
  return {
    id,
    date: fStr(m.date, id.replace(/^daily_/, '')),
    revenueLive: fInt(m.revenueLive),
    revenueCash: fInt(m.revenueCash),
    revenueSandbox: fInt(m.revenueSandbox),
    bookings: fInt(m.bookings),
    newUsers: fInt(m.newUsers),
    scans: fInt(m.scans),
    refunds: fInt(m.refunds),
  };
}

/** True when the doc field exists with a value of any of `types`. */
export function isType(v, type) {
  if (type === 'map') return v != null && typeof v === 'object' && !Array.isArray(v) && typeof v.toDate !== 'function';
  if (type === 'list') return Array.isArray(v);
  if (type === 'string') return typeof v === 'string';
  if (type === 'int') return typeof v === 'number' && Number.isInteger(v);
  if (type === 'timestamp') return v != null && (typeof v.toDate === 'function' || v instanceof Date);
  return false;
}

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
    // FirebaseException has `.code`; a Dart-level error has `.message` text.
    const kind = e?.code ? `firebase:${e.code}` : e?.name === 'FirebaseError' ? `firebase:${e.code}` : 'dart-level';
    items.push({
      name,
      ok: false,
      ms: Date.now() - started,
      detail: `${kind} — ${e?.message ?? String(e)}`,
      // index errors carry the console URL that creates the composite index
      fix: e?.message?.match(/https:\/\/console\.firebase\.google\.com\/\S+/)?.[0] ?? '',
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
    const mark = i.ok ? 'PASS' : 'FAIL';
    console.log(`${mark}  ${i.name.padEnd(width)}  ${String(i.ms).padStart(5)}ms  ${i.detail}`);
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
