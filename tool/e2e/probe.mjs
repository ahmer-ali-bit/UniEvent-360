// Live Firestore probe — runs the SAME queries the System Analytics screen
// runs, against the real project, and parses the results the same way the app
// does. Purpose: turn "KPIs · unknown — Something went wrong" into the exact
// document/field that breaks it, automatically, from CI.
//
// Two layers:
//   1. Admin SDK (service-account secret) — bypasses rules; proves data-shape
//      and parsing errors even when rules deny the read.
//   2. Bot account (email/password secrets) — real rules, real queries over
//      the public REST API; reproduces exactly what the app's console shows.
//
// Exit code 0 = every check passed. Exit code 1 = at least one failed, and the
// failing line names the cause (plus the index-creation URL when Firestore
// returns one).
//
// Mirrors:
//   lib/data/repositories/analytics_repository.dart          (KPIs, Months…)
//   lib/data/repositories/system_analytics_repository.dart   (Top performers…)
//   lib/features/analytics/logic/analytics_logic.dart        (held statuses)
//   lib/data/models/model_utils.dart                         (Fx readers)
import { initializeApp as initClient, deleteApp } from 'firebase/app';
import {
  collection,
  collectionGroup,
  doc,
  documentId,
  getDoc,
  getDocs,
  getCountFromServer,
  getFirestore,
  limit,
  orderBy,
  query,
  Timestamp,
  where,
} from 'firebase/firestore';
import {
  getAuth,
  signInWithCustomToken,
  signInWithEmailAndPassword,
  signOut,
} from 'firebase/auth';
import { Timestamp as AdminTimestamp } from 'firebase-admin/firestore';
import { writeFileSync } from 'node:fs';
import {
  asMap,
  check,
  countOf,
  fInt,
  initAdmin,
  parseDaily,
  parseEvent,
  parseUser,
  printTable,
  writeJson,
} from './lib.mjs';

// ---- constants copied from the Dart source ----
const HELD = ['approved', 'postponed', 'completed'];
const DEPARTMENTS = ['IT', 'CS', 'SE', 'AI', 'EE', 'MATH', 'PHY', 'CHEM', 'BA', 'COM', 'ECO', 'PSY', 'ENG'];
// Collections referenced by the analytics code. One of them may simply not
// exist in a young project; the admin pass treats that as info, not failure.
const TRACKED = [
  ['users', 'users'],
  ['events', 'events'],
  ['auditLogs', 'auditLogs'],
  ['venues', 'venues'],
  ['supportChats', 'supportChats'],
  ['volunteerAssignments', 'volunteerAssignments'],
  ['dutyLogs', 'dutyLogs'],
];
const PKT = 5 * 3600 * 1000;

// ---- period maths copied from ReportPeriod.of / DateUtilsX ----
const toPkt = (ms) => new Date(ms + PKT);
const fromPkt = (y, m, d) => Date.UTC(y, m, d) - PKT;
function monthStartMs(nowMs) {
  const p = toPkt(nowMs);
  return fromPkt(p.getUTCFullYear(), p.getUTCMonth(), 1);
}
function dayKey(ms) {
  const p = toPkt(ms);
  return `${p.getUTCFullYear()}${String(p.getUTCMonth() + 1).padStart(2, '0')}${String(p.getUTCDate()).padStart(2, '0')}`;
}
function monthKey(ms) {
  const p = toPkt(ms);
  return `${p.getUTCFullYear()}${String(p.getUTCMonth() + 1).padStart(2, '0')}`;
}
function lastMonths(nowMs, n = 12) {
  const p = toPkt(nowMs);
  return Array.from({ length: n }, (_, i) =>
    monthKey(fromPkt(p.getUTCFullYear(), p.getUTCMonth() - (n - 1 - i), 1)),
  );
}
function lastDays(nowMs, n = 14) {
  const p = toPkt(nowMs);
  return Array.from({ length: n }, (_, i) =>
    dayKey(fromPkt(p.getUTCFullYear(), p.getUTCMonth(), p.getUTCDate() - (n - 1 - i))),
  );
}

// -------------------------------------------------------------------------
// Layer 1 — Admin SDK: bypasses rules, validates every document's shape.
// -------------------------------------------------------------------------
async function adminProbe(items) {
  const { db } = initAdmin();
  const nowMs = Date.now();
  // The Admin SDK rejects a client-SDK Timestamp ("doesn't match the expected
  // instance — same NPM package"), so this layer uses AdminTimestamp. The two
  // classes are separate even though both are called Timestamp.
  const startTs = AdminTimestamp.fromMillis(monthStartMs(nowMs));
  const nowTs = AdminTimestamp.fromMillis(nowMs);
  const held = () =>
    db
      .collection('events')
      .where('status', 'in', HELD)
      .where('startAt', '>=', startTs)
      .where('startAt', '<', nowTs);

  await check(items, '[admin] events parse (held, this period)', async () => {
    const s = await held().get();
    const bad = [];
    for (const d of s.docs) {
      try {
        parseEvent(d.id, d.data());
      } catch (e) {
        bad.push(`${d.id}: ${e.message}`);
      }
    }
    if (bad.length) throw new Error(bad.slice(0, 5).join(' | '));
    return `${s.size} held events parse cleanly`;
  });

  await check(items, '[admin] events.counters is a map (all events)', async () => {
    const s = await db.collection('events').select('counters').get();
    const bad = s.docs.filter((d) => {
      const c = d.get('counters');
      return c != null && (typeof c !== 'object' || Array.isArray(c));
    });
    if (bad.length) {
      throw new Error(
        `${bad.length} events have a non-map counters (${bad.slice(0, 5).map((d) => d.id).join(', ')})`,
      );
    }
    return `${s.size} events OK`;
  });

  await check(items, '[admin] events.startAt is a Timestamp (fromMap requires it)', async () => {
    const s = await db.collection('events').select('startAt').get();
    const bad = s.docs.filter((d) => {
      const v = d.get('startAt');
      return !(v && typeof v.toDate === 'function');
    });
    if (bad.length) {
      throw new Error(
        `${bad.length} events without a Timestamp startAt: ${bad.slice(0, 5).map((d) => d.id).join(', ')}`,
      );
    }
    return `${s.size} events OK`;
  });

  await check(items, '[admin] events.status are known enum values', async () => {
    const known = new Set(['draft', 'pending', 'approved', 'rejected', 'postponed', 'cancelled', 'completed']);
    const s = await db.collection('events').select('status').get();
    const odd = s.docs.filter((d) => !known.has(d.get('status')));
    if (odd.length) {
      const values = [...new Set(odd.map((d) => JSON.stringify(d.get('status'))))].join(', ');
      throw new Error(`${odd.length} events with an unknown status: ${values}`);
    }
    return `${s.size} events OK`;
  });

  await check(items, '[admin] events.level are known enum values (non-fatal)', async () => {
    const known = new Set(['university', 'faculty', 'department']);
    const s = await db.collection('events').select('level').get();
    const odd = s.docs.filter((d) => {
      const v = d.get('level');
      return v != null && !known.has(v);
    });
    if (odd.length) {
      return `${odd.length} events have level=${JSON.stringify(odd[0].get('level'))} (app falls back)`;
    }
    return `${s.size} events OK`;
  });

  await check(items, '[admin] users parse (all)', async () => {
    const s = await db.collection('users').get();
    const bad = [];
    for (const d of s.docs) {
      try {
        parseUser(d.id, d.data());
      } catch (e) {
        bad.push(`${d.id}: ${e.message}`);
      }
    }
    if (bad.length) throw new Error(bad.slice(0, 5).join(' | '));
    return `${s.size} users parse cleanly`;
  });

  await check(items, '[admin] events.departmentCode + level (KPIs dept rows)', async () => {
    const s = await db.collection('events').select('departmentCode', 'level').get();
    const noDept = s.docs.filter((d) => {
      const lvl = d.get('level');
      return lvl === 'department' && !d.get('departmentCode');
    });
    if (noDept.length) {
      return `${noDept.length} department-level events without departmentCode (they fall out of the KPI rows)`;
    }
    return `${s.size} events OK`;
  });

  await check(items, '[admin] stats docs parse (all)', async () => {
    const s = await db.collection('stats').get();
    const bad = [];
    for (const d of s.docs) {
      try {
        parseDaily(d.id, d.data());
      } catch (e) {
        bad.push(`${d.id}: ${e.message}`);
      }
    }
    if (bad.length) throw new Error(bad.slice(0, 5).join(' | '));
    return `${s.size} stats docs parse cleanly`;
  });

  await check(items, '[admin] collection counts + stats/global', async () => {
    const out = [];
    for (const [name, path] of TRACKED) {
      try {
        out.push(`${name}=${await countOf(db.collection(path))}`);
      } catch (e) {
        // 5 NOT_FOUND means the collection does not exist yet: that is a fact
        // about the project, not a bug in the app.
        out.push(`${name}=${e.code === 5 ? 'absent' : `ERR ${e.code ?? ''}`}`);
      }
    }
    const g = await db.doc('stats/global').get();
    out.push(`stats/global=${g.exists ? `users:${fInt(g.get('totalUsers'))}` : 'missing'}`);
    return out.join(' ');
  });
}

// -------------------------------------------------------------------------
// Layer 2 — Bot account: real rules, real queries, real parsing.
// -------------------------------------------------------------------------
async function clientProbe(projectId, items, label) {
  const cfg = {
    projectId,
    apiKey: process.env.E2E_API_KEY,
    authDomain: process.env.E2E_AUTH_DOMAIN || `${projectId}.firebaseapp.com`,
  };
  const app = initClient(cfg, `${label}-${Date.now()}`);
  const auth = getAuth(app);
  const db = getFirestore(app);
  try {
    // The service account alone can sign the bot in: it mints a custom token
    // for the uid, so no password has to be stored in GitHub.
    const botEmail = process.env.E2E_BOT_EMAIL ?? '';
    const botPassword = process.env.E2E_BOT_PASSWORD ?? '';
    const botUid = process.env.E2E_BOT_UID ?? '';
    let how;
    if (botEmail && botPassword) {
      await signInWithEmailAndPassword(auth, botEmail, botPassword);
      how = `password as ${botEmail}`;
    } else if (botUid) {
      const { auth: adminAuth } = initAdmin();
      const token = await adminAuth.createCustomToken(botUid);
      await signInWithCustomToken(auth, token);
      how = `custom token for uid ${botUid}`;
    } else {
      throw new Error('no bot credentials: set E2E_BOT_EMAIL/E2E_BOT_PASSWORD or E2E_BOT_UID');
    }
    items.push({ name: `[${label}] sign in`, ok: true, ms: 0, detail: `${how} -> uid ${auth.currentUser?.uid}` });

    const nowMs = Date.now();
    const startTs = Timestamp.fromMillis(monthStartMs(nowMs));
    const nowTs = Timestamp.fromMillis(nowMs);
    const uid = auth.currentUser.uid;
    const heldQuery = () =>
      query(
        collection(db, 'events'),
        where('status', 'in', HELD),
        where('startAt', '>=', startTs),
        where('startAt', '<', nowTs),
      );

    // ---- KPIs ----
    await check(items, `[${label}] KPIs · events count()`, async () => {
      const s = await getCountFromServer(heldQuery());
      return `${s.data().count} held events`;
    });
    // The app no longer uses sum(): a sum implies an index on the summed field,
    // which this project does not have. It reads the held events and totals the
    // counters itself, so that is what has to be exercised here.
    await check(items, `[${label}] KPIs · counters of the held events (Dart total)`, async () => {
      const s = await getDocs(heldQuery());
      const totals = { bookings: 0, scanned: 0, ratingSum: 0, ratingCount: 0 };
      for (const d of s.docs) {
        const c = d.get('counters');
        if (c && typeof c === 'object') {
          for (const k of Object.keys(totals)) totals[k] += Number(c[k] ?? 0) || 0;
        }
      }
      return `${s.docs.length} events · bookings=${totals.bookings} scanned=${totals.scanned} ratingSum=${totals.ratingSum} ratingCount=${totals.ratingCount}`;
    });
    for (const [i, t] of [startTs, nowTs].entries()) {
      await check(items, `[${label}] KPIs · users before point ${i}`, async () => {
        const s = await getCountFromServer(query(collection(db, 'users'), where('createdAt', '<', t)));
        return `${s.data().count} users`;
      });
    }
    await check(items, `[${label}] KPIs · days of stats (+ DailyStats.fromMap)`, async () => {
      const keys = lastMonths(nowMs);
      const s = await getDocs(
        query(collection(db, 'stats'), where('date', '>=', `${keys.at(-1)}01`), where('date', '<=', `${keys.at(-1)}31`)),
      );
      const parsed = s.docs.map((d) => parseDaily(d.id, d.data()));
      const empty = parsed.filter((p) => !p.date);
      if (empty.length) throw new Error(`${empty.length} stats docs without a parsable date`);
      return `${parsed.length} daily docs`;
    });
    for (const code of DEPARTMENTS.slice(0, 3)) {
      await check(items, `[${label}] KPIs · dept ${code} count`, async () => {
        const s = await getCountFromServer(
          query(
            collection(db, 'events'),
            where('status', 'in', HELD),
            where('departmentCode', '==', code),
            where('startAt', '>=', startTs),
            where('startAt', '<', nowTs),
          ),
        );
        return `${s.data().count} events`;
      });
    }
    for (const row of ['faculty', 'university']) {
      await check(items, `[${label}] KPIs · level=${row} count`, async () => {
        const s = await getCountFromServer(
          query(
            collection(db, 'events'),
            where('status', 'in', HELD),
            where('level', '==', row),
            where('startAt', '>=', startTs),
            where('startAt', '<', nowTs),
          ),
        );
        return `${s.data().count} events`;
      });
    }

    // ---- Months (rollups + daily docs) ----
    await check(items, `[${label}] Months · stats (month) rollups`, async () => {
      const keys = lastMonths(nowMs);
      const done = keys.slice(0, -1);
      const s = await getDocs(
        query(collection(db, 'stats'), where('month', '>=', done[0]), where('month', '<=', done.at(-1))),
      );
      const bad = s.docs.filter((d) => d.data().month !== d.id.replace('monthly_', ''));
      return `${s.size} rollups, ${bad.length} mismatched ids`;
    });

    // ---- Active users / Departments tab ----
    await check(items, `[${label}] Active users · count(lastLoginAt>=now-24h)`, async () => {
      const s = await getCountFromServer(
        query(collection(db, 'users'), where('lastLoginAt', '>=', Timestamp.fromMillis(nowMs - 24 * 3600 * 1000))),
      );
      return `${s.data().count} active in 24h`;
    });
    await check(items, `[${label}] Departments · count(users.departmentCode)`, async () => {
      const s = await getCountFromServer(query(collection(db, 'users'), where('departmentCode', '==', 'IT')));
      return `${s.data().count} IT users`;
    });

    // ---- Top performers ----
    await check(items, `[${label}] Top performers · events orderBy counters.bookings`, async () => {
      const s = await getDocs(
        query(collection(db, 'events'), where('status', 'in', HELD), orderBy('counters.bookings', 'desc'), limit(10)),
      );
      const events = s.docs.map((d) => parseEvent(d.id, d.data()));
      return `${events.length} candidates, top=${events[0]?.counters.bookings ?? 0}`;
    });
    await check(items, `[${label}] Top performers · users where managerId == me`, async () => {
      const s = await getDocs(query(collection(db, 'users'), where('managerId', '==', uid)));
      return `${s.size} managed organizers`;
    });
    await check(items, `[${label}] Top performers · users by documentId`, async () => {
      const s = await getDocs(query(collection(db, 'users'), where(documentId(), 'in', [uid])));
      return `${s.size} users`;
    });
    // Mirrors SystemAnalyticsRepository.top(): the app reads live stats ONLY
    // for events whose organizer the viewer manages (M31 + privacy #11). Reading
    // an arbitrary event's counters is denied by design, so doing that here
    // would report a rule as broken when the app never makes that read.
    await check(items, `[${label}] Top performers · eventLiveStats (managed only)`, async () => {
      const mine = new Set([
        uid,
        ...(await getDocs(query(collection(db, 'users'), where('managerId', '==', uid)))).docs.map(
          (d) => d.id,
        ),
      ]);
      const s = await getDocs(
        query(
          collection(db, 'events'),
          where('status', 'in', HELD),
          orderBy('counters.bookings', 'desc'),
          limit(10),
        ),
      );
      const managed = s.docs.filter((d) => mine.has(d.data().organizerId));
      if (!managed.length) return 'no managed events: the app reads nothing here (same as the app)';
      const live = await getDoc(doc(db, 'events', managed[0].id, 'stats', 'live'));
      return live.exists() ? 'live stats readable' : 'live doc missing (app falls back to 0)';
    });
    await check(items, `[${label}] Top performers · attendees`, async () => {
      const s = await getDocs(
        query(
          collection(db, 'users'),
          where('role', 'in', ['student', 'volunteer']),
          where('isActive', '==', true),
          orderBy('eventsAttended', 'desc'),
          limit(3),
        ),
      );
      const users = s.docs.map((d) => parseUser(d.id, d.data()));
      return `${users.length} attendees, top=${users[0]?.eventsAttended ?? 0}`;
    });

    // ---- Reported questions (collection group) ----
    await check(items, `[${label}] Reported · collectionGroup questions`, async () => {
      const s = await getCountFromServer(query(collectionGroup(db, 'questions'), where('reportCount', '>=', 3)));
      return `${s.data().count} reported questions`;
    });

    // ---- Firebase usage tab ----
    // One check per collection, but the loop is written so one absent
    // collection reports "absent" instead of aborting the rest.
    for (const [name, path] of TRACKED) {
      await check(items, `[${label}] Firebase · count(${name})`, async () => {
        try {
          const s = await getCountFromServer(collection(db, path));
          return `${s.data().count} docs`;
        } catch (e) {
          if (e?.code === 'not-found') return 'absent (collection does not exist yet)';
          throw e;
        }
      });
    }
    await check(items, `[${label}] Firebase · stats/global`, async () => {
      const s = await getDoc(doc(db, 'stats', 'global'));
      if (!s.exists()) return 'missing (app falls back to zeros)';
      asMap(s.data(), 'stats/global');
      return `totalUsers=${fInt(s.data().totalUsers)}`;
    });
    await check(items, `[${label}] Firebase · events.counters.scanned (Dart total)`, async () => {
      const s = await getDocs(collection(db, 'events'));
      let total = 0;
      for (const d of s.docs) total += Number(d.get('counters')?.scanned ?? 0) || 0;
      return `scanned=${total}`;
    });
    await check(items, `[${label}] Firebase · last 14 daily docs`, async () => {
      const keys = lastDays(nowMs);
      const s = await getDocs(
        query(collection(db, 'stats'), where('date', '>=', keys[0]), where('date', '<=', keys.at(-1))),
      );
      return `${s.size} daily docs`;
    });

    await signOut(auth);
  } finally {
    await deleteApp(app);
  }
}

// -------------------------------------------------------------------------
async function main() {
  const items = [];
  const projectId = process.env.E2E_PROJECT_ID || 'unievent360-ahmer';
  const label = process.env.E2E_LABEL || 'bot';

  const haveServiceAccount =
    (process.env.FIREBASE_SERVICE_ACCOUNT ?? '').trim().startsWith('{') ||
    Boolean(process.env.GOOGLE_APPLICATION_CREDENTIALS);
  if (haveServiceAccount) {
    try {
      await adminProbe(items);
    } catch (e) {
      items.push({ name: '[admin] probe crashed', ok: false, ms: 0, detail: String(e?.message ?? e) });
    }
  } else {
    items.push({ name: '[admin] probe', ok: true, ms: 0, detail: 'skipped — no service account' });
  }

  const haveBot =
    Boolean(process.env.E2E_API_KEY) &&
    ((Boolean(process.env.E2E_BOT_EMAIL) && Boolean(process.env.E2E_BOT_PASSWORD)) ||
      Boolean(process.env.E2E_BOT_UID));
  if (haveBot) {
    try {
      await clientProbe(projectId, items, label);
    } catch (e) {
      items.push({
        name: `[${label}] client probe crashed`,
        ok: false,
        ms: 0,
        detail: `${e?.code ?? ''} ${e?.message ?? e}`.trim(),
      });
    }
  } else {
    items.push({
      name: `[${label}] client probe`,
      ok: true,
      ms: 0,
      detail: 'skipped — E2E_API_KEY plus (E2E_BOT_EMAIL+E2E_BOT_PASSWORD or E2E_BOT_UID) not set',
    });
  }

  const failed = printTable(items, `Live Firestore probe — ${projectId}`);

  // The sandbox cannot download Actions logs (the token gets 403 and the log
  // endpoint answers with an empty body), so the result is written three ways:
  //   1. probe-report.txt  — uploaded as an artifact
  //   2. failing lines     — echoed as ::error:: so they appear as annotations
  //   3. GITHUB_STEP_SUMMARY — visible on the run page without any download
  const lines = items.map((i) =>
    `${i.ok ? 'PASS' : 'FAIL'}\t${i.name}\t${i.ms}ms\t${i.detail}${i.fix ? `\tfix: ${i.fix}` : ''}`,
  );
  const report = [
    `Live Firestore probe — ${projectId}`,
    new Date().toISOString(),
    `node ${process.version}`,
    '',
    ...lines,
    '',
    `${items.length - failed} passed, ${failed} failed`,
  ].join('\n');
  writeJson('probe-report.json', { projectId, at: new Date().toISOString(), items });
  try {
    writeFileSync('probe-report.txt', report);
  } catch {
    /* non-fatal */
  }
  if (process.env.GITHUB_STEP_SUMMARY) {
    try {
      writeFileSync(
        process.env.GITHUB_STEP_SUMMARY,
        `### Live Firestore probe — \`${projectId}\`\n\n\`\`\`\n${report}\n\`\`\`\n`,
        { flag: 'a' },
      );
    } catch {
      /* non-fatal */
    }
  }
  for (const i of items.filter((x) => !x.ok)) {
    const msg = `${i.name}: ${i.detail}`.replace(/::/g, '#').slice(0, 900);
    console.error(`::error title=probe ${i.name}::${msg}`);
  }
  // A green run still has to be readable: the sandbox cannot download the
  // artifact (Azure blob storage is outside its allowlist), so the table is
  // also emitted as annotations. Warnings keep a passing run green.
  const chunk = (text, size = 900) => {
    const parts = [];
    for (let i = 0; i < text.length; i += size) parts.push(text.slice(i, i + size));
    return parts;
  };
  const readable = items
    .map((i) => `${i.ok ? 'PASS' : 'FAIL'} ${i.name} = ${i.detail}`)
    .join('\n')
    .replace(/::/g, '#');
  for (const [n, part] of chunk(readable).entries()) {
    if (part.trim()) {
      console.log(`::warning title=probe report ${n + 1}::${part.replace(/\n/g, ' | ')}`);
    }
  }
  process.exit(failed ? 1 : 0);
}

main().catch((e) => {
  console.error('probe crashed:', e);
  process.exit(1);
});
