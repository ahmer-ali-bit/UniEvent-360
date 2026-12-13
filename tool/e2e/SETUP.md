# CI E2E setup — what you do once, what CI does forever after

Short version:

| You do (10 minutes, once) | CI does (every run, forever) |
| --- | --- |
| Create a service-account key, add it as a secret | Firestore rules tests in the emulator (81) |
| Pick a bot email + password, add two secrets | Creates/repairs the bot account in the real project |
| Paste your `firebase_options.dart` as one secret | Runs every System Analytics query as the bot, names the exact failure |
| (optional) check "run_chrome" | Builds the web app and screenshots the real UI |
| (optional) check "deploy_rules" | Deploys `firestore.rules` + indexes, **only** after the emulator passed |

Nothing here runs on your Mac. The first two steps are the only things I
cannot do for you: GitHub refuses secret writes from my token
(`HTTP 403 Resource not accessible by integration` — verified).

---

## Step 1 — the service account (5 minutes)

This key lets CI read the live project and, if you ask it to, deploy rules.
Treat it like a password.

1. Open **https://console.cloud.google.com/iam-admin/serviceaccounts?project=unievent360-ahmer**
2. Click **Create service account**.
   - Name: `arena-ci`
   - Click **Create and continue**.
3. **Grant these three roles** (Add another role for each):

   | Role | Why |
   | --- | --- |
   | `Cloud Datastore User` | read/write Firestore (the probe + bot profile) |
   | `Firebase Rules Admin` | deploy `firestore.rules` from CI |
   | `Firebase Viewer` | read the web app config (`getConfig`) for the Chrome build |

   Click **Continue**, then **Done**.
4. In the list, click the new `arena-ci` account → **Keys** tab →
   **Add key** → **Create new key** → **JSON** → **Create**.
   A `.json` file downloads. **Do not commit it.** This is the file CI needs.

> If your organization blocks key creation, an alternative is
> `Workload Identity Federation`, but that is a bigger setup. The key is fine
> here: a public repo only ever sees it through an encrypted GitHub secret.

## Step 2 — the QA bot (2 minutes)

Pick any email that is **not** a real IUB student and **not** your own admin
login. It only needs to look like an email; nothing is sent to it.

- Email: for example `qa.bot@unievent360.dev`
- Password: 8+ characters, not reused anywhere

CI creates the account itself (`tool/e2e/bot.mjs` → Firebase Auth) and writes
the profile with `role: superAdmin`, `isActive: true`,
`mustChangePassword: false` — exactly what the app's rules require for the
System Analytics screen. Re-running is safe: an existing account is repaired,
never duplicated.

## Step 3 — `firebase_options.dart` (1 minute)

This file is git-ignored (`lib/firebase_options.dart`) because it holds your
API key. On your Mac:

```bash
cat lib/firebase_options.dart
```

Select **all** of the output and copy it. You will paste it as one secret.

## Step 4 — add the four secrets (2 minutes)

Open **https://github.com/ahmer-ali-bit/UniEvent-360/settings/secrets/actions**

Click **New repository secret** for each:

| Name | Value |
| --- | --- |
| `FIREBASE_SERVICE_ACCOUNT` | the **entire contents** of the JSON file from Step 1 |
| `E2E_BOT_EMAIL` | the bot email from Step 2 |
| `E2E_BOT_PASSWORD` | the bot password from Step 2 |
| `E2E_FIREBASE_OPTIONS_DART` | the **entire contents** of `lib/firebase_options.dart` |

No repository *variables* are needed. A job runs when its secret is present.

## Step 5 — run it

Open **https://github.com/ahmer-ali-bit/UniEvent-360/actions/workflows/e2e.yml**
→ **Run workflow** → choose `main` → **Run workflow**.

What runs, and what each failure means:

| Job | Failing line means |
| --- | --- |
| `Rules (emulator)` | `firestore.rules` is broken in a way the emulator can see (a rule edit I made is wrong) |
| `Probe parser self-test` | the probe's Dart-equivalent parsers drifted from `lib/data/models/model_utils.dart` |
| `Live probe` → `[admin] …` | the **data** is malformed: the line names the doc id and field |
| `Live probe` → `[bot] …` | a **rule** rejects a real query: the line names the query and the fix |
| `Live probe` → `… fix: https://console.firebase…` | a **composite index** is missing: click the link, Create index |
| `Chrome E2E` | the real UI broke; `chrome-e2e-shots` artifact has screenshots |

The probe result is also printed as a table in the job log, so the cause is
visible without downloading anything.

## What this fixes for the current bug

The console says `KPIs · unknown — Something went wrong` and the app's
`ErrorMapper` proves `unknown` is only produced by a **Dart-level** error
(a cast/type failure), never by a `FirebaseException` — those map to
`permission-denied`, `failed-precondition`, `resource-exhausted`, …
(The mapping table is `lib/core/errors/error_mapper.dart`; the only caller
that can produce `unknown` from real data is `Fx`/`fromMap` parsing.)

So when the probe runs, one of these will be printed:

- `[admin] events parse … ev_XXXX: type 'String' is not a subtype of type 'Timestamp' — events/ev_XXXX.startAt`
  → that exact document is the bug; the code fix is in the app, the data fix
  is that one field.
- `[bot] KPIs · sum(counters.bookings) → firebase:failed-precondition … fix: https://console.firebase…`
  → the missing index is named by the link.
- `[bot] KPIs · events count() → firebase:permission-denied`
  → a rule blocks the query; the emulator run proves which rule.

No guessing: the line names the document, the field, the query, or the index.

