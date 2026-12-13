# The four repository secrets — and the 2-minute way to make them

Repo: `ahmer-ali-bit/UniEvent-360` → Settings → Secrets and variables → Actions
→ **New repository secret**.

Add all four. Names must match exactly.

---

## 1. `FIREBASE_SERVICE_ACCOUNT`

> **Do this in the FIREBASE console, not the Google Cloud console.** Your GCP
> page shows “Select a project” with `iam.serviceAccounts.list: Missing`, which
> means that Google account has no role on `unievent360-ahmer` there. Creating a
> service account there is impossible until someone grants a role. The Firebase
> console does not need any of that.

### The 2-minute route (works today)

1. Open **https://console.firebase.google.com/project/unievent360-ahmer/settings/serviceaccounts/adminsdk**
2. You will see one row: the **Firebase Admin SDK** service account
   (`firebase-adminsdk-…@unievent360-ahmer.iam.gserviceaccount.com`).
3. Click **Generate new private key** → **Generate key**.
4. A file downloads: `unievent360-ahmer-firebase-adminsdk-xxxxx.json`
5. Open it in a text editor, select **everything** (`{` … `}`), and paste that
   as the secret value.

That key can: read/write Firestore, create the bot user, run the whole live
probe. It is also the **only** thing needed for the probe and the Chrome E2E.

### Do I also need the “Roles” list from the old instructions?

No. The `arena-ci` custom service account with `Cloud Datastore User` +
`Firebase Rules Admin` + `Firebase Viewer` was the plan before we knew the GCP
console is locked. The Firebase Admin SDK key covers the same ground for the
probe. **Rules can still be deployed** with this key, because
`tool/e2e/deploy_rules.mjs` calls the Firestore Admin REST API directly instead
of `firebase deploy`, which would have needed IAM.

If the deploy ever answers **403**, then (and only then) the key needs one more
grant, and there are two ways:

- **No GCP access needed:** Firebase console → **Authentication → Users** →
  open your own account (`ahmerabid776@gmail.com`) → **Account permissions** →
  grant **Editor**. This makes your Google account an Editor on the project, so
  the Google Cloud console stops saying “Select a project”, and you can then
  open the Admin SDK service account there and add any role.
- **If you have another Google account** that already sees the project in the
  Google Cloud console, sign the browser in as that account instead.

If neither is possible, leave deploy to me only when the Firebase-side
“Ruleset is too complex” limit is fixed — the probe and the Chrome E2E work
without any rules deploy.

### Is one secret enough?

**Yes, for the real question.** The probe has two layers:

| Layer | Needs | What it finds |
| --- | --- | --- |
| Admin SDK | only `FIREBASE_SERVICE_ACCOUNT` | the **exact document + field** that breaks the app (this is what makes `unknown` show up) |
| Bot account | + `E2E_BOT_EMAIL` / `E2E_BOT_PASSWORD` | whether a **rule** rejects a query the admin layer could read |

So with only the service-account key you already get the answer to “why does
System Analytics fail”. Add the bot later if the admin layer comes back clean
and the failure is therefore a permissions problem.

## 2. `E2E_BOT_EMAIL`

Any address that is not a real student and not your admin login. Nothing is
sent to it. Example: `qa.bot@unievent360.dev`

## 3. `E2E_BOT_PASSWORD`

8+ characters, not reused anywhere. CI creates the account the first time and
repairs it later; you never sign in with it by hand.

## 4. `E2E_FIREBASE_OPTIONS_DART`

The **entire contents** of `lib/firebase_options.dart` on your Mac:

```bash
cat lib/firebase_options.dart
```

Check it first (it is the same check CI runs):

```bash
node tool/e2e/web_options.mjs lib/firebase_options.dart
```

Expected:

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

The key facts: `appId` ends in `:web:` and `projectId` is `unievent360-ahmer`.
If it prints `no web entry found`, run
`flutterfire configure --platforms=android,ios,web` once.

---

## What runs when

Every push that touches `firestore.rules`, `firestore.indexes.json`,
`tool/e2e/**` or the workflow:

| Job | Needs a secret? | What it proves |
| --- | --- | --- |
| Rules (emulator) | no | 81 rules tests in a local Firestore |
| Probe parser self-test | no | the probe reads documents exactly like the app |
| Live probe | **yes** | every System Analytics query as the bot against the real project |
| Chrome E2E | opt-in | the real UI in Chromium, screenshots kept |
| Deploy rules | opt-in | compiles, then releases rules + indexes |

Opt-in means: Actions tab → **E2E · Live project** → **Run workflow** → set
`run_chrome` or `deploy_rules` to `yes`.

On `main` a missing secret is an error (the live probe is the gate). On any
other branch it is a warning, so a branch stays green while the rules and
parser tests still run.
