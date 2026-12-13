// Dart-equivalent readers for Firestore maps — a faithful mirror of
// lib/data/models/model_utils.dart (`Fx`). Kept free of Firebase imports so
// parse.test.mjs can run with plain node and no npm install.

/** Same tolerances as `Fx.integer`. */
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
  throw new Error(
    `type '${v?.constructor?.name ?? typeof v}' is not a subtype of type 'Map<String, dynamic>' — ${where}`,
  );
}

/** Throws the way Dart would when a Timestamp field is not a timestamp. */
export function asTimestamp(v, where, { required = false } = {}) {
  if (v == null) {
    if (required) throw new Error(`type 'Null' is not a subtype of type 'Timestamp' — ${where}`);
    return null;
  }
  if (v instanceof Date) return v;
  if (typeof v.toDate === 'function') return v.toDate();
  throw new Error(
    `type '${v?.constructor?.name ?? typeof v}' is not a subtype of type 'Timestamp' — ${where}`,
  );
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
  if (type === 'map') {
    return (
      v != null && typeof v === 'object' && !Array.isArray(v) && typeof v.toDate !== 'function'
    );
  }
  if (type === 'list') return Array.isArray(v);
  if (type === 'string') return typeof v === 'string';
  if (type === 'int') return Number.isInteger(v);
  if (type === 'timestamp') return v != null && (typeof v.toDate === 'function' || v instanceof Date);
  return false;
}
