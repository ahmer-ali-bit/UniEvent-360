# What to put in the four repository secrets

Repo: `ahmer-ali-bit/UniEvent-360` → Settings → Secrets and variables → Actions
→ **New repository secret** (the green button in your screenshot).

Add these four, one at a time. Names must match exactly.

---

## 1. `FIREBASE_SERVICE_ACCOUNT`

The **entire contents** of the service-account JSON file (including the outer
`{` and `}`). Everything is on one or many lines — paste it as-is; GitHub keeps
the newlines.

To create it: Google Cloud console → project `unievent360-ahmer` →
**IAM & Admin → Service Accounts → Create service account**

- Name: `arena-ci`
- Roles (add all three):
  - `Cloud Datastore User` — read/write Firestore (the probe + bot profile)
  - `Firebase Rules Admin` — deploy `firestore.rules` from CI
  - `Firebase Viewer` — read the web app config for the Chrome build
- Then: open the account → **Keys** → **Add key** → **Create new key** →
  **JSON** → Create. A `.json` file downloads.

Do not commit that file and do not paste it anywhere except this secret.

## 2. `E2E_BOT_EMAIL`

Any address that is not a real student and not your own admin login. Nothing is
ever sent to it. Example: `qa.bot@unievent360.dev`

## 3. `E2E_BOT_PASSWORD`

8+ characters, not reused anywhere. CI creates the account itself the first
time and repairs it on later runs; you never sign in with it by hand.

## 4. `E2E_FIREBASE_OPTIONS_DART`

The **entire contents** of `lib/firebase_options.dart` on your Mac:

```bash
cat lib/firebase_options.dart
```

Copy everything from the first `//` line to the last `}`. The file is
git-ignored, so this secret is the only way CI can reach your project's keys.

Before pasting, you can check the file locally with the validator in this
folder (it is the same check CI runs):

```bash
node tool/e2e/web_options.mjs lib/firebase_options.dart
```

Good output looks like:

```
entries found: android, ios, web
picked web: {
  "name": "web",
  "apiKey": "AIzaSy…",
  "appId": "1:417072675416:web:1867b9f1dc34d69d3a282d",
  "messagingSenderId": "417072675416",
  "projectId": "unievent360-ahmer",
  "authDomain": "unievent360-ahmer.firebaseapp.com",
  "storageBucket": "unievent360-ahmer.firebasestorage.app"
}
```

The important line is `appId` ending in `:web:` and `projectId` being
`unievent360-ahmer`. If it says `no web entry found`, re-run
`flutterfire configure --platforms=android,ios,web` so a web app exists.

---

## After all four exist

Nothing to click beyond that. The next push to `main` that touches
`firestore.rules`, `firestore.indexes.json`, `tool/e2e/**` or the workflow runs:

1. **Rules (emulator)** — the 81 rules tests, no credentials needed
2. **Probe parser self-test** — the probe's Dart-equivalent readers + the web
   config picker
3. **Live probe** — signs in as the bot, runs every System Analytics query
   against the real project, and prints a PASS/FAIL line per query. A failure
   names the document/field, the missing index URL, or the rule that rejected it
4. **Chrome E2E** / **Deploy rules** — only from the Actions tab, by running the
   workflow with `run_chrome` / `deploy_rules` set to `yes`

On `main` a missing secret is an error (the live probe is the gate). On a
feature branch it is a warning, so branches stay green while the rules and
parser tests still run.
