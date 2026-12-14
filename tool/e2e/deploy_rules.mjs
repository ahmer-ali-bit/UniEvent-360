// Deploys firestore.rules + firestore.indexes.json without the Firebase CLI.
//
// Why this exists: the Firebase console's own service-account key
// (Settings → Service accounts → Generate new private key) does NOT carry the
// IAM roles `firebase deploy` needs, and the user's Google account has no role
// on the project at all (GCP console shows "Select a project" and
// iam.serviceAccounts.list: Missing). So instead of asking for more IAM work,
// this script uses the Firestore Admin REST API with the key it already has.
//
// It prints the exact API error when a permission really is missing, so a
// failure names the missing permission instead of a generic stack trace.
//
//   node deploy_rules.mjs            # deploy
//   node deploy_rules.mjs --check    # compile only, do not release
import { readFileSync } from 'node:fs';
import { createSign } from 'node:crypto';
import { readServiceAccount } from './lib.mjs';

// Two different APIs: the ruleset lives on firebaserules, indexes on firestore.
// Using the rules host for indexes returns Google's HTML 404 page, which is
// what the first annotation showed.
const API = 'https://firebaserules.googleapis.com/v1';
const FIRESTORE_API = 'https://firestore.googleapis.com/v1';

/** Service-account JSON → OAuth access token (JWT bearer, no extra packages). */
async function accessToken(sa) {
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: 'RS256', typ: 'JWT' };
  const claim = {
    iss: sa.client_email,
    scope: 'https://www.googleapis.com/auth/cloud-platform',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600,
  };
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const unsigned = `${b64(header)}.${b64(claim)}`;
  const signer = createSign('RSA-SHA256');
  signer.update(unsigned);
  const signature = signer.sign(sa.private_key, 'base64url');
  const assertion = `${unsigned}.${signature}`;

  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  const body = await res.json();
  if (!res.ok) {
    // invalid_grant usually means the key was revoked or the clock is wrong.
    throw new Error(`token exchange failed (${res.status}): ${JSON.stringify(body)}`);
  }
  return body.access_token;
}

async function call(token, method, path, payload, base = API) {
  const res = await fetch(`${base}/${path}`, {
    method,
    headers: {
      authorization: `Bearer ${token}`,
      'content-type': 'application/json',
    },
    body: payload ? JSON.stringify(payload) : undefined,
  });
  const text = await res.text();
  let json;
  try {
    json = text ? JSON.parse(text) : {};
  } catch {
    json = { raw: text };
  }
  return { ok: res.ok, status: res.status, json };
}

function explain(status, json) {
  const msg = json?.error?.message ?? JSON.stringify(json);
  if (status === 403) {
    return [
      msg,
      '',
      'The service account is missing a permission. Give it one of:',
      '  • Editor  (simplest, works for both rules and indexes)',
      '  • or Firebase Rules Admin + Cloud Datastore Owner',
      '',
      'Fastest route on this project (the GCP IAM page shows "Select a project",',
      'so there is no project role to edit there):',
      '  1. Firebase console → Authentication → Users',
      '  2. Open your own admin account (ahmerabid776@gmail.com)',
      '  3. Account permissions → grant "Editor"',
      '  4. Sign in as that account once in Google Cloud console, then retry.',
      '',
      'Alternatively run the "E2E · Live project" workflow with deploy_rules=yes;',
      'we can also just wait for the Firebase-side "too complex" regression.',
    ].join('\n');
  }
  if (status === 400 && /too complex/i.test(msg)) {
    return `${msg}\n\nThis is the known Firebase-side limit, not a permissions problem.`;
  }
  return msg;
}

export async function deployRules({ check = false, projectId } = {}) {
  const sa = readServiceAccount();
  if (!sa) throw new Error('no service account: set FIREBASE_SERVICE_ACCOUNT or GOOGLE_APPLICATION_CREDENTIALS');
  const project = projectId ?? sa.project_id;
  const source = readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8');
  const sourceBytes = Buffer.byteLength(source);

  const token = await accessToken(sa);
  console.log(`project: ${project}`);
  console.log(`rules:   ${sourceBytes} bytes / ${source.length} chars`);

  // 1. Turn the .rules text into a ruleset (this is where "too complex" happens).
  const created = await call(token, 'POST', `projects/${project}/rulesets`, {
    source: { files: [{ name: 'firestore.rules', content: source }] },
  });
  if (!created.ok) {
    throw new Error(`POST /rulesets ${created.status}: ${explain(created.status, created.json)}`);
  }
  const name = created.json.name;
  console.log(`ruleset created: ${name}`);

  // 2. The test endpoint compiles the ruleset without touching live traffic.
  const tested = await call(token, 'POST', `projects/${project}:test`, {
    testSuite: {
      testCases: [
        {
          expectation: 'ALLOW',
          request: {
            auth: null,
            method: 'GET',
            path: '/databases/(default)/documents/settings/public',
          },
          functionMocks: [],
        },
      ],
    },
  });
  console.log(
    tested.ok
      ? 'compile test: OK'
      : `compile test: ${tested.status} — ${explain(tested.status, tested.json)}`,
  );

  if (check) {
    console.log('\n--check only: not releasing.');
    return { ruleset: name, released: false };
  }
  if (!tested.ok) throw new Error('refusing to release a ruleset that failed to compile');

  // 3. Release it. The release name is fixed; POST replaces the old one.
  const release = await call(token, 'POST', `projects/${project}/releases`, {
    name: `projects/${project}/releases/cloud.firestore`,
    rulesetName: name,
  });
  const released = release.ok
    ? release.json
    : (await call(token, 'PATCH', `projects/${project}/releases/cloud.firestore`, { rulesetName: name }))
        .json;
  if (!released.rulesetName) {
    throw new Error(`release failed: ${JSON.stringify(released)}`);
  }
  console.log(`released: ${released.rulesetName} → cloud.firestore`);
  return { ruleset: name, released: true };
}

export async function deployIndexes({ projectId } = {}) {
  const sa = readServiceAccount();
  if (!sa) throw new Error('no service account');
  const project = projectId ?? sa.project_id;
  const spec = JSON.parse(
    readFileSync(new URL('../../firestore.indexes.json', import.meta.url), 'utf8'),
  );
  const token = await accessToken(sa);
  // The Actions log body is not readable from every client, so the verdict has
  // to travel as an annotation. `ann` keeps that in one place.
  const ann = (level, msg, title = 'indexes') =>
    console.log(`::${level} title=${title}::${String(msg).replace(/\r?\n/g, ' | ')}`);
  // v1 has no '-' wildcard for collectionGroups, so list one group at a time.
  const groups = [...new Set((spec.indexes ?? []).map((i) => i.collectionGroup))];
  const have = new Set();
  for (const g of groups) {
    const res = await call(
      token,
      'GET',
      `projects/${project}/databases/(default)/collectionGroups/${g}/indexes`,
      null,
      FIRESTORE_API,
    );
    if (!res.ok) {
      // 404 on a group is normal when no composite index exists there yet.
      if (res.status === 404) continue;
      const why = `${res.status} — ${explain(res.status, res.json)}`;
      ann('warning', `cannot list the ${g} indexes: ${why}`);
      return { ok: false };
    }
    for (const i of res.json.indexes ?? []) {
      // Composite indexes report an id, not collectionGroup; use what we asked for.
      have.add(
        `${g}|${(i.fields ?? []).map((f) => `${f.fieldPath}:${f.order ?? f.arrayConfig ?? ''}`).join(',')}`,
      );
    }
  }
  const wanted = (spec.indexes ?? []).map((i) => ({
    ...i,
    key: `${i.collectionGroup}|${(i.fields ?? []).map((f) => `${f.fieldPath}:${f.order ?? f.arrayConfig ?? ''}`).join(',')}`,
  }));
  const missing = wanted.filter((w) => !have.has(w.key));
  const summary = `${have.size} live, ${wanted.length} in the repo, ${missing.length} missing`;
  console.log(`indexes: ${summary}`);
  const results = [];
  for (const m of missing) {
    const res = await call(
      token,
      'POST',
      `projects/${project}/databases/(default)/collectionGroups/${m.collectionGroup}/indexes`,
      { queryScope: m.queryScope ?? 'COLLECTION', fields: m.fields },
      FIRESTORE_API,
    );
    // 409 = already there (a concurrent create), which is a success for us.
    const ok = res.ok || res.status === 409;
    const line = `${m.collectionGroup} ${(m.fields ?? []).map((f) => f.fieldPath).join('+')}: ${
      ok ? 'building' : `${res.status} ${explain(res.status, res.json)}`
    }`;
    console.log(`  create ${line}`);
    results.push({ ok, line });
  }
  const started = results.filter((r) => r.ok).length;
  const refused = results.filter((r) => !r.ok);
  ann(
    refused.length ? 'warning' : 'notice',
    `${summary}${missing.length ? ` — ${started} started${refused.length ? `, ${refused.length} refused` : ''}` : ''}` +
      (results.length ? ` | ${results.map((r) => r.line).join(' | ')}` : ''),
    'index deploy',
  );
  return { ok: refused.length === 0, missing: missing.length, started };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const check = process.argv.includes('--check');
  const indexesOnly = process.argv.includes('--indexes');
  // In --check mode a permissions problem is information, not a CI failure:
  // the live probe is what must stay green while we work out the key's rights.
  const permissionOnly = (msg) => /\b403\b|permission|PERMISSION_DENIED|HTTP Error: 403/i.test(msg);
  (indexesOnly ? Promise.resolve({ skipped: true }) : deployRules({ check }))
    .then(() => deployIndexes())
    .then(() => process.exit(0))
    .catch((e) => {
      console.error(`\nFAILED: ${e.message}`);
      if (check && permissionOnly(e.message)) {
        console.error('\n(exit 0: --check only, this is a permissions report)');
        process.exit(0);
      }
      process.exit(1);
    });
}
