# Security controls and residual risks

## Controls in this release

- **Verified student onboarding:** Firestore only accepts a new student profile when the Firebase Auth token has `email_verified == true`. The profile and `rollNumbers/{ROLL}` lock must be written atomically. The app now sends the verification email first and creates the profile only in the verified complete-profile flow.
- **Venue slot integrity:** organizers can submit events but cannot create, overwrite, or delete venue schedule locks. The app writes schedule slots during admin review, and the approval/postpone transaction re-checks clashes against the latest schedule. Active admins and Super Admins remain trusted writers.
- **Payout account integrity:** an active organizer/admin/Super Admin may create or update only their own account document. The schema is exact, wallet numbers and IBANs are validated, timestamps must be server time, and deletion is denied. Active signed-in users can read payout details so students can pay organizers.
- **Regression coverage:** `tool/rules_test/rules.test.mjs` contains 97 Firestore emulator tests, including verified/unverified signup, schedule ownership, and payout validation. The E2E workflow runs these against the Firestore emulator; Flutter analyze/tests and the web build run in Flutter CI.

Run rules tests from `tool/rules_test` with `npm test` (requires Java and a downloadable Firestore emulator). The Arena sandbox cannot download the emulator jar, so that suite must be confirmed in CI.

## Known limits — not a 100% security guarantee

This app intentionally uses Firebase's Spark plan and has no trusted server/Cloud Functions. Some operations therefore rely on authenticated clients. The following are accepted residual risks and should not be treated as authoritative security or accounting records:

- Authenticated users can monotonically increase fields in `stats/global` and `stats/daily_*`; the rules prevent decreasing counters but cannot prove that each increment corresponds to a real event. Monthly rollups are restricted to staff, but are still client-written. Do not use these aggregates as a financial ledger or fraud-proof audit source.
- An active user can create a schema-valid notification for an arbitrary recipient. Rules validate the payload and sender identity, not whether the sender is entitled to notify that recipient; spam or misleading notifications remain possible.
- Audit-log writes are append-only and the actor's active role is checked, but the client can still assert an allowed action and target. The log is useful operational history, not a cryptographically trusted record of what happened.
- Organizer-or-above users can read other user profiles; this is used by staff and volunteer workflows, but exposes profile/contact fields to those roles. Keep staff accounts limited and protected.
- Active admins/Super Admins can directly create or update venue schedule documents. The app uses reviewed transactions and clash checks, but rules do not bind every schedule mutation to a particular event decision. Protect privileged accounts.
- The Firebase client does not enforce App Check. Cloudinary uploads use an unsigned client preset; restrict that preset and monitor its quota. These controls are outside Firestore Rules.
- An unverified Firebase Auth account can occupy an email address until it is recovered or removed. It cannot create a Firestore profile or roll-number lock; the email owner may need Firebase's account-recovery flow if the address is already registered.

A merge does **not** deploy `firestore.rules` to Firebase. Production remains governed by the currently deployed rules until the updated ruleset is deployed and verified. Security-sensitive releases should pass the emulator job first, then use the repository's manual `deploy-rules` workflow or an approved Firebase deployment process.
