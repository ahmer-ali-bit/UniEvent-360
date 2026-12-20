// Prints "<apiKey> <authDomain>" for the project's web app, read from the
// Firebase Management API with the service account.
//
// Why: the client-SDK probe needs a web apiKey to reach Firestore, and that key
// normally lives in the git-ignored lib/firebase_options.dart. Reading it here
// means the rules layer needs no extra secret.
//
//   node fetch_web_config.mjs      # prints "AIza… unievent360-ahmer.firebaseapp.com"
//
// Exits 1 with a one-line reason when the API refuses (for example a key
// without the Firebase Viewer role); the workflow treats that as "skip the
// rules layer", never as a hard failure.
import { readServiceAccount } from './lib.mjs';
import { createSign } from 'node:crypto';

const PROJECT = process.env.E2E_PROJECT_ID ?? 'unievent360-ahmer';

async function accessToken(sa) {
  const now = Math.floor(Date.now() / 1000);
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const unsigned =
    b64({ alg: 'RS256', typ: 'JWT' }) +
    '.' +
    b64({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/cloud-platform',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    });
  const signer = createSign('RSA-SHA256');
  signer.update(unsigned);
  const assertion = `${unsigned}.${signer.sign(sa.private_key, 'base64url')}`;
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  const body = await res.json();
  if (!res.ok) throw new Error(`token: ${res.status} ${body.error_description ?? body.error}`);
  return body.access_token;
}

async function main() {
  const sa = readServiceAccount();
  if (!sa) {
    console.error('no service account');
    process.exit(1);
  }
  let token;
  try {
    token = await accessToken(sa);
  } catch (e) {
    console.error(e.message);
    process.exit(1);
  }

  const res = await fetch(
    `https://firebase.googleapis.com/v1beta1/projects/${PROJECT}/webApps`,
    { headers: { authorization: `Bearer ${token}` } },
  );
  if (!res.ok) {
    console.error(`webApps: ${res.status} ${(await res.text()).slice(0, 200)}`);
    process.exit(1);
  }
  const apps = (await res.json()).apps ?? [];
  const app = apps.find((a) => a.appId.includes(':web:')) ?? apps[0];
  if (!app) {
    console.error('no web app registered for this project');
    process.exit(1);
  }

  const cfgRes = await fetch(
    `https://firebase.googleapis.com/v1beta1/projects/${PROJECT}/webApps/${app.appId}/config`,
    { headers: { authorization: `Bearer ${token}` } },
  );
  if (!cfgRes.ok) {
    console.error(`webApps.config: ${cfgRes.status} ${(await cfgRes.text()).slice(0, 200)}`);
    process.exit(1);
  }
  const cfg = await cfgRes.json();
  if (!cfg.apiKey) {
    console.error('config has no apiKey');
    process.exit(1);
  }
  // The workflow reads two space-separated fields on one line.
  process.stdout.write(`${cfg.apiKey} ${cfg.authDomain ?? `${PROJECT}.firebaseapp.com`}\n`);
}

main().catch((e) => {
  console.error(String(e?.message ?? e));
  process.exit(1);
});
