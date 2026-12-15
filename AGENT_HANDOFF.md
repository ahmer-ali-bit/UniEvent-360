# UniEvent 360 — Agent Handoff (read this fully before doing anything)

> This file is the complete memory of a long previous Arena Agent-Mode chat in which the
> **whole app was built**. You are continuing that same chat. Act as if you were there.
> The repo you are reading IS the project:
> `https://github.com/ahmer-ali-bit/UniEvent-360` (branch `main`, project root = repo root).
>
> **No passwords or secret keys are written in this file** (the repo is public).
> The user keeps them on his Mac and in his Google Drive.

---

## 0. First things to do in the new chat

1. Read this file completely. Then skim `README.md`, `pubspec.yaml`, `lib/main.dart`, `lib/app.dart`,
   `lib/core/router/app_router.dart`, `lib/core/router/role_tabs.dart`, `firestore.rules`.
2. **Sandbox reality check (Section 9b first!):** the Arena sandbox can NOT install Flutter (blocked
   hosts). Do not retry. Push with `git`/`gh` (Section 10) and let **GitHub Actions** run
   `flutter analyze` + the full test suite on every push; read results from check-run annotations.
3. If the sandbox *does* have the full network, set up per Section 9 (clone, Flutter **3.44.0**, swap,
   `flutter pub get`, placeholder `lib/firebase_options.dart`) and run `flutter analyze`
   (expect `No issues found!`). The full suite (+1650 tests) takes ~10 min, run it in the background.
4. Confirm `git push` + `gh` work (Section 10) so you know how you will push.
5. Reply to the user in **Roman Urdu**, short and to the point, and continue from **Section 12 (where we left off)**.

---

## 1. Project identity

| Item | Value |
|---|---|
| App | **UniEvent 360**: university event management + QR ticketing (multi-role) |
| Student / developer | **Ahmer Ali** (roll **S23BINFT1M01017**), BS IT, Dept of IT, **The Islamia University of Bahawalpur (IUB)** |
| Supervisor | **Sir Wahaj Ali** |
| Type | Final Year Project (FYP); a viva is coming later |
| Stack | Flutter (Android + iOS + Web), Provider, go_router, Firebase **Spark (FREE)** |
| Firebase project | `unievent360-ahmer` (Spark plan, Firestore region **asia-south1**) |
| Auth | Email/Password **only** |
| Super Admin | `ahmerabid776@gmail.com` (Ahmer Ali). The user's GitHub is `ahmer-ali-bit` |
| Images | Cloudinary, free unsigned upload preset (values live in `env.json`) |
| Maps | flutter_map + OSM / Esri / Carto tiles, Photon search, FOSSGIS routing (all free, no key) |
| Bundle IDs | iOS `com.example.unievent360`, Android `com.example.unievent_360` (**do NOT change**) |
| Maps userAgent package | `pk.edu.iub.unievent360` |
| Source docs in repo | `UniEvent_360_SRS_v2_Updated.md/.docx` (SRS FR001–FR018), `UniEvent 360.docx`, `UniEvenrt 360_SDD.docx` |

Modules **M01–M33 are all complete, except M13**, which was dropped (no referral/points system).
68 screens. Phone and web layouts are done for every module. 18 "change requests", 4 QA fixes and the
email-link fix are also implemented.

---

## 2. How to work with this user (VERY IMPORTANT)

### Communication
- Reply in **Roman Urdu**, simple language, **to the point**. No long extra descriptions
  ("ye extra description na do sath… to the point").
- Go **step by step**. Give one step (or a small group of commands), then **wait for his report**.
- Terminal commands go in separate code blocks so he can copy them easily. iPhone and Chrome run commands are given **separately**.
- Use `ask_user` only for real ambiguities. Otherwise decide yourself, like a senior developer.
- He often sends screenshots. Read them carefully.

### NEW workflow (from now on): YOU push to GitHub
- The user finds copy-pasting code hard. **Do not paste code files in chat any more.**
- You edit the code in your sandbox clone, verify it (analyze + tests + rules tests where relevant),
  then **push to GitHub yourself** (Section 10). In chat, write only:
  1. a 2–5 line summary of what changed (Roman Urdu), and
  2. the exact commands he must run on the Mac (`git pull`, plus `flutter pub get` / deploy / run as needed).
- Small changes still need full verification. Never push code that does not pass `flutter analyze`.

### Standing rules from the user (still active)
- **Firebase FREE Spark plan ONLY.** No Blaze, no Cloud Functions, no Firebase Storage (Blaze-only since Feb 2026),
  no paid APIs (Google Maps was rejected because it needs billing). All logic must work on the client + security rules.
  Payments must be free, safe and secure.
- **Never ask him to run `flutter upgrade`.** The project targets **Flutter 3.44.0 / Dart 3.12.0**.
  (On Dec 6 his Mac had 3.50.1; it was downgraded back to 3.44.0 with `git checkout 3.44.0` in the Flutter SDK.)
- Continue in the EXISTING project. Only small platform-file additions are allowed.
- Firebase setup is done via the CLI, not the console, when possible.
- **Provider** state management. Theme **Indigo** primary + white (accent orange).
- **Android + iOS + Web.** Every feature needs both a phone layout AND a proper wide/web layout.
  Web layouts can use grids/tables, master-detail, 2-column forms, dialogs/side panels, KPI cards + charts,
  hover states, tooltips and shortcuts.
- **Web layout style:**
  - Students/volunteers get a *website* look: dark-indigo top navbar, white content, footer.
  - Organizer/admin/superAdmin get a *SaaS dashboard* look: dark-indigo collapsible sidebar, white top bar, light grey content area.
- **Beautiful, polished, "Figma-like", SIMPLE + UNIQUE** layout with **rich smooth animations** everywhere
  (use your own initiative). Match the design images; improve only when clearly better.
- **Fully responsive, ZERO overflow** (also with the keyboard open) on small and large phones and tablets.
- Every feature must be **fully working and professional, like real apps**. **No extra/unused code.** Add or
  update **tests** with every change.
- **Admin powers:** Admin has all powers, refined by scope (Section 5). **Super Admin can create Super Admins**;
  nobody can deactivate or demote a Super Admin.
- **Register:** no IUB toggle and no roll field. The roll = the local part of the `@iub.edu.pk` email; the department is derived from it.
  **No Google sign-in, no guest/non-IUB sign-up.**
- **Outsiders:** department-level events are open to other departments; faculty-level events to other faculties; nobody outside the university.
- **Event location:** a manual venue name AND a map search pick are both allowed. Seats are typed manually, never auto-filled.
- **Booking/payment fully secure:** Sandbox + Manual Verify. The client can never self-confirm a paid booking.
- flutter_tts Swift Package Manager warning on iOS: **ignore it**.
- iOS build problems are fixed **in code** (e.g. `device_info_plus` was removed), never by asking him to update Xcode.
- **"Change-noting mode":** when he sends a list of change requests and says to note them, reply only
  "Noted ✅" and add them to a pending list. Implement them only when he asks.
- When he asks **"kya baaki hai"** (what is left), remind him of the FULL pending list (Section 14).
- "FINAL Reply 3/3" (release steps) is **postponed until he asks** (Section 14).

---

## 3. Versions and environment

- **Flutter 3.44.0 (stable), Dart 3.12.0.** `pubspec.yaml` has `sdk: ^3.12.0`.
- Flutter 3.47+ deprecates `package:flutter/material.dart` → `material_ui`, which gives 284 analyzer infos. That is why
  we stay on 3.44.0. Do NOT migrate imports.
- Main packages: provider, go_router 18, firebase_core 4 / firebase_auth 6 / cloud_firestore 6,
  cached_network_image, shimmer, image_picker, flutter_image_compress, http, uuid, crypto, encrypt,
  qr_flutter, mobile_scanner 7, flutter_local_notifications 22, timezone, flutter_timezone (unused, to be removed),
  geolocator, permission_handler, flutter_map 8, url_launcher, share_plus, pdf, printing, path_provider, intl,
  connectivity_plus 7.0.0 (pinned), internet_connection_checker_plus, fl_chart, shared_preferences,
  smooth_page_indicator, equatable, flutter_animate, animations, confetti, package_info_plus, flutter_tts,
  wakelock_plus, web, crop_your_image.
- Dev packages: flutter_lints, mocktail, fake_cloud_firestore, fake_async, flutter_launcher_icons, flutter_native_splash.
- iOS deployment target 15.0 (all three Runner configs). `ios/Podfile` pins `platform :ios, '15.0'` and
  its `post_install` lifts any pod still below 15.0. No DEVELOPMENT_TEAM is committed (he selects the Team in Xcode himself).
  - If a Mac reports `firebase-core requires minimum platform version 15.0 ... but this target supports 13.0`,
    the **local** `ios/Runner.xcodeproj/project.pbxproj` has drifted (a locally edited copy wins over the
    committed one; the repo never contained 13.0). Fix: `bash tool/doctor_ios.sh --fix`, then
    `flutter clean && flutter pub get`, then reset Xcode's package cache (File > Packages > Reset Package Caches).

### Compile-time config (`env.json`, git-ignored)
`lib/core/config/app_config.dart` reads (via `--dart-define-from-file=env.json`):
`CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_UPLOAD_PRESET`, `QR_AES_KEY` (exactly 32 chars), `QR_HMAC_KEY`,
`SUPPORT_EMAIL`, `SUPPORT_PHONE`. The template is `env.example.json`. The user has a real `env.json` on his Mac (new QR keys
made on Dec 6, so old tickets are invalid, which is fine). **Never commit env.json.**

### Run commands (Mac)
```bash
flutter run -d "iPhone 16 Pro" --dart-define-from-file=env.json                                # iOS simulator
flutter run -d chrome --web-port 5050 --dart-define-from-file=env.json                         # Chrome
flutter run --release -d 00008020-001024D03E23002E --dart-define-from-file=env.json            # his real iPhone (wireless)
flutter analyze && flutter test --concurrency=1                                                # expect +1654
```
`.vscode/launch.json` has Debug + Release configs with env.json.

---

## 4. Repo layout and architecture

```
lib/
  main.dart            Firebase init (try/catch → firebaseReady), notifications, DeviceMeta, prefs, MultiProvider
  app.dart             UniEventApp: providers + MaterialApp.router
  firebase_options.dart  (git-ignored; generated by `flutterfire configure`)
  core/
    config/            app_config.dart (env)
    constants/         enums, departments (IUB faculties/departments + roll program codes), firestore_paths,
                       permissions, pref_keys, event_categories, interest_tags, app_constants
    errors/            app_exception, error_guard, error_mapper
    router/            app_router.dart (~1156 lines), route_names, route_guard, role_tabs (~306), route_open, transitions
    theme/             app_colors, app_spacing, app_radius, app_text_styles, app_shadows, app_motion, app_theme, theme_provider
    utils/             validators, formatters, date_utils, responsive (screenWidth), extensions (palette), roll_number_parser, ...
    widgets/           AppButton, AppTextField, AppDropdown, AppAppBar, CleanHeader, cards, charts, skeleton, toast,
                       animations/ (staggered_item, gooey_loader, morph_switcher, ...), web_frame_scope, widgets.dart (barrel)
  data/
    models/            user_model, event_model, booking_models, payment_models, venue_model, stats_models, ...
    repositories/      one per domain (auth, event, approval, booking, ticket, scan, admin_user, organizer_scope, ...)
    services/          cloudinary, qr_crypto, payment_gateway, *_pdf_service, geocoding (Photon), route_service, staff_account_service, ...
  features/<feature>/{logic,screens,widgets}
      analytics approvals attendance audit auth booking bookmarks certificates dev discovery duty event_details
      events feedback inventory lifecycle maps notifications profile qa reports scanner settings shell support
      tickets users venues volunteers waitlist
  providers/           ~60 ChangeNotifier providers
test/                  core/ data/ features/ providers/ router/ widgets/ helpers/ (fakes) — 203 dart files, 1654 tests
tool/
  rules_test/          rules.test.mjs (97 tests, Firestore emulator), package.json, firebase.json
  setup_action_page.py puts the web apiKey into hosting/auth/action.html (+ tries to set the auth action URL)
  make_super_admin.py  one-time Super Admin bootstrap via REST (system/bootstrap lock doc)
  brand/brand_assets_test.dart, m07_rules.txt (reference)
hosting/auth/action.html   our own email-action page (verify / reset), served by Firebase Hosting
firestore.rules (~2260 lines)   firestore.indexes.json (~73 composite indexes)   firebase.json   .firebaserc
flutter_launcher_icons.yaml, flutter_native_splash.yaml, assets/branding/{app_icon,app_logo}.png, assets/fonts (Inter, Cinzel, ...)
```

### Role tabs (bottom nav on phone / sidebar or navbar on web)
- Student: Home, Explore, Tickets, Saved, Profile
- Volunteer: Scanner, Attendance, Duty, Profile
- Organizer: Dashboard, Create, Bookings, Reports, Profile
- Admin: Dashboard, Approvals, Venues, Users, Profile
- Super Admin: Overview, Approvals, Users, Audit, Settings

### Firestore collections (see `lib/core/constants/firestore_paths.dart`)
`users/{uid}` (+ `bookmarks`), `rollNumbers/{ROLL}`, `settings/app`, `settings/public`, `venues`, `venueSchedules`,
`events/{id}` (+ `inventory`, `stats/live`, `holds/{uid}`, `waitlist`, `feedback`, `questions/.../replies`, `qaMeta`),
`bookings/{eventId}_{uid}`, `tickets/{orderId}_{seat}`, `scans`, `paymentRefs/{method}_{TID}`, `payoutAccounts`,
`notifications`, `supportChats/{uid}/messages`, `volunteerAssignments/{eventId}_{uid}`, `dutyLogs`, `auditLogs`,
`stats/global`, `stats/daily_{day}`, `stats/monthly_{month}`, `system/bootstrap`.

---

## 5. Domain model: roles, scope, approval, privacy

- `UserRole`: student(0) < volunteer(1) < organizer(2) < admin(3) < superAdmin(4).
- User fields include: rollNumber, departmentCode/Name, facultyCode/Name, role, isActive, createdBy,
  mustChangePassword, statusReason, **scopeLevel** (university/faculty/department), **scopeCode**, **managerId/managerName**.
- **Scoped admins:** Department admins (e.g. IT, CS) and faculty admins create their OWN organizers (`managerId` = that admin).
- **#13 (decided):** the organizer picks the event **level only for the audience** (department / faculty / university).
  The **approver is ALWAYS the organizer's own admin** (`event.approverId` = `users.managerId`). Organizers made by the Super Admin
  are approved by the Super Admin.
- The Super Admin sees ALL events (approvals list), but:
- **#11 (decided):** revenue, bookings and private data are visible only to the organizer + that organizer's own admin.
  **The Super Admin also sees these only for his own organizers.**
  - Side effect: whole-collection queries/counts on `bookings`/`scans` by the SA or admins are **denied** by the rules → use
    the stats counters or per-event sums instead.
- Users and Venues management is global (changed Oct 27).
- **Role ownership (#10):** only the creator can change or remove a role they gave (organizer by its admin, volunteer by its organizer).
- **Who can create whom:**
  - The SA can create superAdmin / admin / organizer / volunteer. A super admin's volunteer can use any Gmail.
  - Admins can create organizer / volunteer, and these MUST use an **in-scope IUB roll-number email** (e.g. `s23binft1m01019@iub.edu.pk`).
  - Error texts: 'Student emails can only be organizers or volunteers',
    'Use their IUB roll-number email (e.g. s23binft1m01017@iub.edu.pk)', 'This student is not in {scope}',
    'This student already has an account — find them in Users and change their role'.
  - The Department field in the create form is free-typeable.
- **Staff first login:** Verify email FIRST (with resend), then the Set Password screen
  (Temporary, New, Confirm, 'Save & Continue'). Accounts are created client-side (no Admin SDK on Spark), see `staff_account_service.dart`.
- **Roll number parsing:** e.g. `S23BINFT1M01017` → batch 2023, program BINFT → IT dept.
  Program codes: BINFT→IT, BCSF→CS, BSWE→SE, BARIN→AI, BDSC→CS.

---

## 6. Key flows (what exists)

### Auth
- Register only with `@iub.edu.pk`. The roll and department are derived. Email verification is required. Login has a rate limiter.
- Student profile + roll lock are created only after verification in the complete-profile flow; rules require the verified-email token claim.
- **Email link problem (important, unresolved on Google's side):** Firebase sends verify/reset links through
  `/__/auth/links` with an **empty `apiKey=`** (a backend bug on new projects), so the default page shows "page mode is invalid".
  - Changing the Auth action URL/template is **locked** (`EMAIL_TEMPLATE_UPDATE_NOT_ALLOWED`, a Google "business decision"; console AND API). **Do not retry.**
  - Our fix:
    1. Our own page `hosting/auth/action.html` (it gets the web apiKey from `tool/setup_action_page.py`), deployed on Firebase Hosting.
    2. `ActionCodeSettings(url, handleCodeInApp: true)`.
    3. In-app **"Paste it here"** sheet (`email_link_sheet.dart` + `email_action_link.dart` parser, which handles `/__/auth/links` too).
  - A Firebase Support ticket (asking them to fix the backend apiKey mapping) is still pending on the user's side.
  - Error texts: 'This link is invalid or was already used.', 'This link has expired. Please request a new one.',
    'Incorrect email or password.'

### Events (organizer)
- Multi-step form (`event_form_screen.dart` + `event_form_steps.dart`), preview, drafts.
- Strings: 'Save Draft', 'Draft saved', 'Preview', 'Submit for Approval', 'Submitted for approval!',
  'Rejected by admin', 'Resubmit for Approval', 'Resubmitted!', 'Free event', 'Type a venue', 'Total seats'.
- The venue is typed (free text) and/or picked on a map (Photon search with a bbox around Bahawalpur). Seats are typed manually.
- The level (department/faculty/university) controls the audience. A refund policy note is shown to students when refunds are on.
- Lifecycle: postpone / cancel (with refunds), completed, certificates.

### Approvals (admin / SA)
- `approvals_screen.dart`, `event_review_screen.dart`, `admin_dashboard_screen.dart`.
- Strings: 'Approve & Publish', 'Event approved and published', 'Reject', 'Event rejected. Organizer notified.',
  'All caught up!', 'Your admin scope is not set'.

### Booking and payment (M07; no server, all in rules)
- Modes: **sandbox / live / offline**.
  - Sandbox TID format `TXN_[0-9]{6}_[A-Z2-9]{5}`.
  - Live → status `pending` with a **compulsory receipt screenshot**; the organizer verifies it manually.
  - #6 (decided): the sandbox stays unchanged (no screenshot).
- Booking ID `{eventId}_{uid}` (**1 ticket per student per event**). Ticket ID `{orderId}_{seat}`. Seat hold lasts 10 min.
  TID lock doc `paymentRefs/{method}_{TID}` (no reuse). Refund cutoff is 24 h (or the organizer's note).
- Bookings, holds, inventory and stats change in ONE transaction, and the rules cross-check them. The client can never confirm a paid booking itself.
- Walk-in tickets: "Pay via Cash" / "Pay via Account", with a history of issued tickets.

### Tickets / QR / scanner
- The QR payload is AES-256 encrypted + HMAC signed (keys from env). The ticket shows the student's full data (name, roll, department, batch, email).
- Ticket PDF available.
- Volunteers scan via `mobile_scanner`. A scan needs the assignment doc `volunteerAssignments/{eventId}_{uid}`. Live attendance, duty, gates (add + delete).

### Other features
Discovery/search/map view, event details (gallery, speakers, Q&A, reviews), saved events, waitlist,
notifications (local + in-app), support chat/inbox, reports + exports (PDF/CSV), admin analytics,
**System Analytics** (SA; tabs Overview, Users, Events, Revenue, Firebase), audit logs (+ PDF), system settings,
maintenance mode, profile (avatar crop, interests, change password, delete account), certificates.

---

## 7. Firebase

- **Spark plan only.** Used: Auth (Email/Password), Firestore, Hosting.
  - Spark quotas: 1 GiB storage, 50K reads / 20K writes / 20K deletes per day. Exceeding a quota stops that product for the month.
  - Images go to **Cloudinary** (not Firebase Storage).
- `firebase.json`: firestore rules/indexes + hosting (site `unievent360-ahmer`, public dir `hosting`, cleanUrls,
  `/auth/**` no-store headers). `.firebaserc` default project = `unievent360-ahmer`.
- Hosting URL: `https://unievent360-ahmer.web.app/auth/action`.
- Deploy (from the Mac, after `firebase login`). Deploy rules and indexes **separately** (more reliable):
  ```bash
  firebase deploy --only firestore:rules
  firebase deploy --only firestore:indexes
  firebase deploy --only hosting
  ```
  If auth fails: `firebase login --reauth`.
- The last known deployed rules = the QA-fix version (~2260 lines). Indexes deployed (73). Hosting deployed with the key.
  After the Mac reset, **redeploy rules + indexes from the repo to be sure** once the Firebase CLI works.
- **Firestore rules pitfalls:** pass helper arguments individually; there is a shared `get()` budget per request; `let` is only allowed inside functions;
  scans need the assignment doc.
- **Aggregations on real Firestore:** sum ONE field per aggregate query (multiple fields need a composite index, and
  docs missing any field are skipped). An empty set returns 0. `cloud_firestore` must be imported with `hide count`, and aggregates
  with `as fs show count, sum`.
- Super Admin bootstrap: `tool/make_super_admin.py` (already done for ahmerabid776@gmail.com).

---

## 8. Design system

- Colors: primary **#4F46E5** (indigo), accent **#F97316**, success #16A34A, warning #F59E0B, error #DC2626.
- AppSpacing: xxs2 xs4 sm8 md12 lg16 xl20 xxl24 xxxl32 huge40. AppRadius: sm10 md16 lg20 xl28 pill.
- "Wide" layout = `maxWidth >= 900 || WebFrameScope.active`.
- Widget APIs (use exactly these):
  - `AppButton(label, onPressed, variant, size, icon, isLoading, fullWidth)`.
  - `AppAppBar(title, subtitle, actions, showBack, onBack)`. `CleanHeader` has **no** onBack.
  - `AppDropdown<T>(items, itemLabel, onChanged, value, label, hint, prefixIcon, validator, enabled)`.
  - `AppTextField` has no errorText, and its label is `Text.rich` → in tests use `find.textContaining(label, findRichText: true)`.
  - `context.showToast(msg, type: ToastType.x)`. `Validators.requiredField('...')`.
  - There is no `Skeleton` widget; use `SkeletonBox` / `ShimmerList`.
  - Animations: only `.staggered(i)` / `.fadeInUp()` helpers. Use `RadioGroup`.
  - Import `responsive.dart` (`screenWidth`), `extensions.dart` (`palette`), `app_motion.dart` and `WebFrameScope` explicitly.
  - `SettingsSection` uppercases its titles.
  - `UserModel.copyWith` has no createdAt/uid; `BookingModel.copyWith` has no holderRoll.
- Layout gotchas: no `Expanded` inside an unbounded Row; no `LayoutBuilder` inside `IntrinsicHeight`;
  never `push` a shell location; never set a controller `.text` inside `build`. ShellRoute for pushed pages was rejected.

---

## 9. Sandbox setup for YOU (verify before every push)

> **⚠️ Dec 6, 2026 — the current Arena sandbox has NO Flutter/Dart and cannot install it.**
> Network is allowlisted to `github.com`, `codeload.github.com`, `api.github.com`, `registry.npmjs.org`, `pypi.org`,
> `files.pythonhosted.org` only, so `storage.googleapis.com` (Flutter/Dart SDK, pub.dev) and `dl.google.com` are blocked.
> **However GitHub Actions DOES work here** — see Section 9b. Every push is verified by CI; no need to ask the user to run
> `flutter analyze` / `flutter test` on the Mac. If a future sandbox has the full network, the commands below work again.

The sandbox has about 2 GB RAM, so create a swap file first. A reset wipes /tmp, .cache, swap and node_modules.
```bash
# swap (check: cat /proc/swaps)
sudo fallocate -l 4G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile

# clone
cd /home/user && git clone https://github.com/ahmer-ali-bit/UniEvent-360.git && cd UniEvent-360

# Flutter 3.44.0 (Linux)
mkdir -p /home/user/.cache/sdk && cd /home/user/.cache/sdk && \
  curl -sL https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.44.0-stable.tar.xz | tar xJ
git config --global --add safe.directory '*'
export PATH=/home/user/.cache/sdk/flutter/bin:$PATH PUB_CACHE=/home/user/.cache/pub FLUTTER_SUPPRESS_ANALYTICS=true CI=true
cd /home/user/UniEvent-360 && flutter pub get
```

**Create the placeholder `lib/firebase_options.dart`** (it is git-ignored, so it is never pushed. Do NOT commit it):
```dart
// PLACEHOLDER — this file is REPLACED when you run:  flutterfire configure
// Until then the app still opens (Firebase features stay off).
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      'Firebase is not configured yet. Run `flutterfire configure` in the project folder.',
    );
  }
}
```

Verify:
```bash
flutter analyze                          # must be: No issues found!
setsid bash -c 'flutter test --concurrency=1 > /home/user/full.log 2>&1' &   # ~8–10 min; poll the tail of full.log
```
Expected: **+1654: All tests passed!** (on the last full run it was +1653, and 1 test was added afterwards).

**Firestore rules tests (97) with the emulator.** These need Java ≥ 21 + Node:
```bash
mkdir -p /home/user/emu && cd /home/user/emu
curl -sL "https://api.adoptium.net/v3/binary/latest/21/ga/linux/x64/jdk/hotspot/normal/eclipse" -o jdk.tgz && mkdir jdk && tar xzf jdk.tgz -C jdk --strip-components=1
cp /home/user/UniEvent-360/tool/rules_test/package.json . && npm install firebase-tools@^15 && npm install
cd /home/user/UniEvent-360/tool/rules_test && ln -sfn /home/user/emu/node_modules node_modules && \
export JAVA_HOME=/home/user/emu/jdk && export PATH=$JAVA_HOME/bin:$PATH && \
/home/user/emu/node_modules/.bin/firebase emulators:exec --only firestore --project demo-unievent "node rules.test.mjs"
```
Run them whenever `firestore.rules` changes. Add tests to `rules.test.mjs` for new rules. Note: the emulator does not enforce indexes.

### Test-writing rules (learned the hard way)
- Call `TestWidgetsFlutterBinding.ensureInitialized()`. Run with `--concurrency=1`.
- Use looped `pump()`, **not** `pumpAndSettle` (infinite animations).
- Dialog buttons: use `.last`. Use fake Firestore inside `tester.runAsync`.
  `scrollUntilVisible(..., scrollable: find.byType(Scrollable).last)`.
- Screens that use SharedPreferences need `Provider<SharedPreferences>.value` in tests.
- mocktail: don't name locals `verify`; use `hide AuthProvider` with firebase_auth; make methods async when the test expects Future errors.
- fake_cloud_firestore: batches must be ≤500; DateTime reads back as local time; `sum()` on missing nested fields throws; use `FieldValue.delete()`.
- Sorts need a tie-break. Use `Future.wait<Object>`. Set `MultiPage maxPages` for pdf.
- `test/widgets/auth_screens_test.dart` contains an overflow-matrix harness (many screen sizes + keyboard), reusable for responsiveness checks.

---

## 9b. SANDBOX LIMITATION + CI (added 6 Dec 2026, IMPORTANT)

The Arena sandbox can ONLY reach `github.com`, `api.github.com`, `codeload.github.com`,
`registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org`.
**`storage.googleapis.com` / `pub.dev` / `dl.google.com` are blocked**, so the Flutter SDK
can NOT be downloaded and `flutter pub get` / `flutter analyze` / `flutter test` can NOT run
inside the sandbox. Do not waste a turn retrying (openssl SSL_ERROR_SYSCALL / EOF).

**Verification therefore happens in GitHub Actions:**

- `.github/workflows/flutter-ci.yml` — on every push: Flutter 3.44.0, copies
  `tool/ci/firebase_options.placeholder.dart` → `lib/firebase_options.dart`, runs
  `flutter analyze` and `flutter test --concurrency=1 --reporter json`.
- A **web release build** (`flutter build web --release`) runs after the tests on every push, so a
  deploy can never hit a build error that CI did not see.
- `tool/ci/summarize_tests.py` turns the JSON report into check-run **annotations**
  (`::error title=FAILED <test>`) because the raw job log is NOT downloadable from the sandbox.
- Read results with:
  ```bash
  gh api "repos/ahmer-ali-bit/UniEvent-360/actions/runs?per_page=1" --jq '.workflow_runs[]|"\(.id) \(.status) \(.conclusion//"")"'
  suite=$(gh api repos/ahmer-ali-bit/UniEvent-360/actions/runs/<RUN_ID> --jq .check_suite_id)
  cr=$(gh api repos/ahmer-ali-bit/UniEvent-360/check-suites/$suite/check-runs --jq '.check_runs[0].id')
  gh api repos/ahmer-ali-bit/UniEvent-360/check-runs/$cr/annotations --jq '.[]|"\(.title) :: \(.message)"'
  ```
- Analyzer errors are annotated too (same trick), so "analyze is clean" is verifiable.
- Keep it green: never push without a green run.

## 9c. SELF-DRIVEN TESTING (CI E2E, added 6 Dec 2026, branch `arena/554df3cf`)

The user asked for the agent to test/debug without him. What actually became
possible, and what did not (all verified, not assumed):

| Capability | Where | Status |
| --- | --- | --- |
| Flutter analyze + 1664 tests + web build | GitHub Actions (`flutter-ci.yml`) | ✅ already in use |
| 97 Firestore rules tests (emulator, needs Java) | `e2e.yml` → `rules` job | ✅ runners have Java 21; sandbox does not |
| Live queries against the real project, as the bot | `e2e.yml` → `live-probe` | ✅ once the 4 secrets are added |
| Create/repair the QA bot account | `tool/e2e/bot.mjs` (Admin SDK) | ✅ idempotent |
| Real Chrome UI + screenshots + console capture | `e2e.yml` → `chrome` (dispatch: `run_chrome`) | ✅ Playwright, artifacts |
| Deploy `firestore.rules` from CI | `e2e.yml` → `deploy-rules` (dispatch: `deploy_rules`) | ✅ after the emulator passes |
| Drive the iOS simulator on the user's Mac | — | ❌ impossible; Mac-only bugs stay with him |
| Write GitHub secrets / dispatch workflows | — | ❌ token gets `HTTP 403 Resource not accessible by integration` |

**Why the probe exists:** `unknown` in the UI is only produced by a
**Dart-level** throw (`error_mapper.dart` maps every `FirebaseException` to its
real code, so `permission-denied` / `failed-precondition` / … would show
instead). The only path from real data to `unknown` is parsing
(`Fx`/`fromMap`). `probe.mjs` therefore parses every document exactly like the
app. `parse.test.mjs` guards that mirror in CI.

**Files:** `tool/e2e/{probe,bot,lib,chrome,web_options,parse.test}.mjs`,
`doctor.sh`, `SETUP.md`; workflow `.github/workflows/e2e.yml`.

**Two workflow gotchas learned here (do not repeat):**
1. GitHub **rejects** a job-level `if:` that references `secrets.*`. Read
   secrets only in `env:` and fail a step with a message naming the missing one.
2. If the workflow's YAML schema is invalid, GitHub names the workflow after
   its path (`.github/workflows/e2e.yml`) and records a run with **zero jobs**
   ("This run likely failed because of a workflow file issue"). Check
   `gh api repos/.../actions/workflows` — a correct one shows `name` + `active`.
   `flutter_bootstrap.js` is generated by the Flutter build; it is not a
   missing asset.

### Fixture clock (test/helpers/test_clock.dart)

The old suite hard-coded October/November **2026** dates. Once the real clock passed them,
~23 tests failed for no code reason (upcoming events became past, day keys/month rollups
moved). Fix: every dated fixture adds `monthShift` — a whole number of **months AND weeks**,
picked from the 1st of one 31-day month to the 1st of a later 31-day month whose distance is a
multiple of 7. So day-of-month, month distance and weekdays all stay exactly as written while the
scenario stays ≥ 10 days ahead of the real clock. `monthShift` grows over time on its own; never
hard-code a shifted date or key.

Helpers in `test/helpers/test_clock.dart`:
`shiftPkt(month, day, [hour])` (a PKT instant), `shiftDate(month, day)` (a plain calendar day, for
custom ranges), `shiftDayKey(month, day)` (`yyyyMMdd`), `shiftMonthKey(month)` (`yyyyMM`),
`shiftedNow`, `shiftedMonthAgo(n)`.

Rules for new tests:
- Never write a literal `'2026…'` date/key in a shifted fixture, seed or expectation — always compute.
- Prefer deriving the expectation from the object under test (`w.start`, `ExportWindow(...).label`),
  but never make an assertion self-fulfilling (don't compare a label with that same label builder
  unless something else pins the value too).

Status: **DONE — the whole suite is green in CI (run 47653012057).** Analyze clean, all tests pass.

---

## 10. GitHub workflow (agent ↔ user)

- **Read:** clone the public repo (Section 9). Always `git pull` before you start new work.
- **Push:** use the Arena **GitHub connector** (`list_connector_tools` with `github`, then use its tools to commit the changed files).
  - Prefer committing straight to `main` if the tool allows it (the user wants it simple).
  - If the connector works with a branch + Pull Request, open the PR and **merge it yourself** if a tool allows it. Otherwise give the
    user the PR link and tell him to press "Merge pull request" → "Confirm merge".

- **Read:** clone the public repo (Section 9). Always `git pull` before you start new work.
- **Push (Dec 6, 2026 — worked out):** the Arena `github` connector is **not available** (`unsupported`). Use the pre-authenticated
  `git` + `gh` CLI in the sandbox instead (identity `Ahmer Ali <ahmerabid776@gmail.com>`, works for `git push` and `gh`):
  ```bash
  git checkout -B arena/<session>-unievent-360   # the session branch (never push anywhere else)
  git commit -am "Fix: ..." && git push origin HEAD
  gh pr create --base main --head arena/<session>-unievent-360 --title "..." --body "..."
  gh pr merge <n> --merge        # must be the LAST command in the chain
  ```
  The user then gets one short summary + `git pull` on the Mac.
  - Never ask the user to paste a token in chat.
  - Commit messages: short English, e.g. `Fix: System Analytics overview permission (QA-B1)`.
- **Never commit:** `env.json`, `lib/firebase_options.dart`, `android/app/google-services.json`,
  `ios/Runner/GoogleService-Info.plist`, `ios/firebase_app_id_file.json`, `.kilo/`, `build/`, `.dart_tool/`, `node_modules`.
  `.gitignore` already covers them.
- **After every push, tell the user:**
  ```bash
  cd ~/Documents/Flutter/"My Projects"/unievent_360 && git pull
  ```
  plus, only when needed:
  - `flutter pub get` (pubspec changed)
  - `firebase deploy --only firestore:rules` / `firebase deploy --only firestore:indexes` / `firebase deploy --only hosting`
  - the run command(s)
- **Mac-side caveats:**
  - If `git pull` complains about local changes (e.g. `pubspec.lock`, `ios/Podfile.lock`, `ios/Runner.xcodeproj/project.pbxproj`,
    android gradle files or `firebase.json` changed by `flutterfire configure` / `pod install`), tell him:
    `git add . && git commit -m "Mac local changes" && git pull --no-rebase && git push`. Then pull those changes into your clone too.
  - `hosting/auth/action.html` is marked `git update-index --skip-worktree` on the Mac, because his local copy has the real web
    apiKey injected while the repo keeps the `__API_KEY__` placeholder.
    - If you ever change that file, he must first run
      `git update-index --no-skip-worktree hosting/auth/action.html && git checkout hosting/auth/action.html`, then `git pull`,
      then `python3 tool/setup_action_page.py`, then `git update-index --skip-worktree hosting/auth/action.html`, then `firebase deploy --only hosting`.
  - Also keep the placeholder `"__API_KEY__"` in the repo copy of action.html. Never commit a real key.
- Git identity on the Mac: `Ahmer Ali <ahmerabid776@gmail.com>`. HTTPS + a Personal Access Token is saved in the macOS Keychain.

---

## 11. User's Mac environment (after a Mac reset on Dec 6, 2026)

- macOS 15.8.3, **Intel** Mac, zsh, username `apple`.
  - Project path: `/Users/apple/Documents/Flutter/My Projects/unievent_360` (note the space in "My Projects", so quote it).
- Flutter **3.44.0** (downgraded from 3.50.1 via `git checkout 3.44.0` inside the Flutter SDK; channel shows `[user-branch]`, which is fine).
- Xcode 16.4, Android SDK 36, Chrome. flutter doctor only shows the "Intel Macs deprecated" warning.
- **Homebrew cannot be installed** (since Sept 2026 the official installer refuses Intel Macs). There is no npm/node.
  Use instead:
  - Firebase CLI standalone: `curl -sL https://firebase.tools | bash`
  - CocoaPods: `sudo gem install cocoapods`. If the old system Ruby fails, find an alternative (e.g. pin older dependency gems).
    MacPorts still supports Intel.
- `flutterfire_cli` 1.5.0 is activated (`~/.pub-cache/bin` was added to `~/.zshrc`).
- His iPhone device id: `00008020-001024D03E23002E`. The Xcode signing Team must be re-selected after the reset (part of the final steps).
- Temurin/Java 21 status on the Mac is unknown (only needed for Android builds if Gradle complains).
- `env.json` was created on the Mac. Remind him to keep a copy in Google Drive.
- He uses VS Code (`open -a "Visual Studio Code" <file>`). Long terminal pastes (heredocs) break for him, so avoid them.
  If a file must be edited by hand, have him open it in VS Code. Mostly you push, so this should be rare.

### Restore status (as of this handoff)
- ✅ Project restored from a zip, git repo created and pushed (commits `728efef`, merge `b7a889e`, `8b1eb04`, `59bb762` README).
- ✅ `env.json`, `flutter pub get`, launcher icons + splash generated. ✅ Flutter 3.44.0.
- ⏳ The user was given these steps; **results are NOT reported yet**:
  1. `cd ~/Documents/Flutter/"My Projects"/unievent_360 && flutter pub get && flutter analyze && flutter test --concurrency=1` → expect clean + 1654
  2. `curl -sL https://firebase.tools | bash` → `firebase --version && firebase login`
  3. `flutterfire configure --project=unievent360-ahmer --platforms=android,ios,web` → then `python3 tool/setup_action_page.py`
     → then (after the skip-worktree note above) `firebase deploy --only hosting`
  4. `sudo gem install cocoapods && pod --version`
- After these: redeploy rules + indexes, then commit+push the Mac-side generated changes (gradle / pbxproj / firebase.json /
  lock files), then run on the iPhone simulator + Chrome, then continue QA.
- `lib/firebase_options.dart` on the Mac is still the placeholder until flutterfire configure succeeds. Earlier the configure failed only because
  the Firebase CLI was missing.

---

## 12. WHERE WE LEFT OFF (continue from here)

As of 6 Dec 2026 (this chat):

**Session log**
- ✅ `AGENT_HANDOFF.md` at the repo root, merged into `main` (PR #2).
- ✅ CI (`.github/workflows/flutter-ci.yml`) added, green: analyze clean + full test suite passing.
- ✅ Time-dependent test suite fixed for good: `test/helpers/test_clock.dart` shifts every dated
  fixture forward (whole months AND whole weeks), so day-of-month, month distance and weekdays all
  stay as written. 23 date failures → 0, no app code changed.
- ✅ PR #3 **merged into `main`** (2026-12-06 13:37 UTC, merge commit `91cbf8b`). The session branch is
  identical to `main` from here on.
- ⏳ Waiting on the user: (a) results of the 4 restore steps (Section 11), (b) the Chrome DevTools
  console error for **QA-B1**.

**Next steps, in order**
1. Ask for the results of the 4 restore steps (Section 11) and fix whatever fails.
2. Continue the QA walkthrough (Section 13); fix **QA-B1** once the console error is known.
3. Then the remaining QA flows (student, volunteer, organizers, admins, web layouts).

### Sandbox facts worth remembering
- Swap file: `sudo fallocate -l 4G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile`.
- `gh` works as `ahmer-ali-bit`; `git push` to the Arena session branch works; **GitHub Actions works**.
- Node/npm and `python3` are available; Flutter/Dart cannot be installed (blocked hosts).

## 13. QA walkthrough status

Goal (user's words): complete deep testing of every panel, "kuch bi miss na ho", step by step, easy.
Devices: iOS simulator, Chrome, wireless iPhone, Android emulator if needed. Use **his own created accounts**:

| Account | Email | Notes |
|---|---|---|
| Super Admin | ahmerabid776@gmail.com | his own password |
| IT Admin | ahmerabid776+itadmin@gmail.com | Department · IT |
| IT Organizer | s23binft1m01019@iub.edu.pk | created by IT Admin; suggested new password `Org@2026` |
| CS Admin | ahmerabid776+csadmin@gmail.com | Department · CS |
| Uni Organizer | ahmerabid776+uniorg@gmail.com | |
| Test Volunteer | ahmerabid776+vol1@gmail.com | |

The temporary passwords are with the user (not in this public file). A FOC (faculty) admin was not created yet.
After the Mac reset the data is still in Firebase (cloud), so the accounts still exist.

- Done and reported: STEP 1, STEP 2A, STEP 2B (SA panel, user creation, etc.).
  - 5 issues found in round 1 → fixed: SA Overview layout, Department free-typeable, roll-number email rule for
    dept/faculty organizers/volunteers, "page mode is invalid" email page.
  - System Analytics error → **still open as QA-B1**.
- **Sent but NOT yet reported:** checks C5 (1–3), C6, C7, D2, D4 (1–2) and **STEP 2C-1 (E1–E5)**:
  - Log in as the IT Organizer → set the password `Org@2026`.
  - Create the event **'IT Tech Talk 2026'** (free, 50 seats, venue 'IT Seminar Hall') and **'Reject Test'** (Rs. 200, 30 seats).
  - The IT Admin approves one and rejects the other.
  - The SA and CS Admin must NOT see them in their approvals; check notifications.
  - The organizer resubmits the rejected one with 40 seats.
  - Ask him to (re)do and report these after the restore.
- Next QA steps after that: student flows (register with an IUB email, browse, book free + paid sandbox, ticket/QR, saved,
  waitlist, Q&A, rating), volunteer flows (scanner, attendance, duty), organizer extras (bookings, verify payments,
  walk-in, volunteers/gates, reports/exports, postpone/cancel/refund), admin/SA extras (venues, users, audit,
  settings, analytics), web layouts for every role, and responsiveness/overflow checks.

**QA-B1 — FIXED (6 Dec 2026).** System Analytics used to show a blank
"Something went wrong" page when ANY one of its 7 overview queries failed, so the cause was invisible.
Now `SystemAnalyticsProvider.load()` runs each block on its own (KPIs, Months, Active users,
Departments, Categories, Top performers, Firebase usage) and:
- the blocks that work still render (no more blank page),
- a warning banner at the top lists every failed block as `Name · <error code> — message`,
- the console logs `System Analytics "<block>" failed: <code> — <message>` (tag `M31`),
- only when *every* block fails does the full-page error state appear.
Tests: `test/providers/system_analytics_provider_test.dart` (5 new cases incl. retry clearing the banner)
and `test/widgets/system_analytics_screen_test.dart` ("a failing block tells which query failed").
**When the user next opens `/system/analytics`, the banner itself will name the failing query** — read it,
then either add the missing index to `firestore.indexes.json` or adjust the rule.

---

## 13b. Session log — 6 Dec 2026 (evening, branch `arena/47aaa82a`)

All merged to `main` (PRs #8, #9), CI green on every push (analyze + full tests + web release build).

- **PR #8** — `SavedAction.restricted` ("Not for you"): a department/faculty event with
  `allowOutsiders = false` saved by a student of another department no longer offers "Book Now".
  Rule matches `PricingCalculator.canBook`. Tested.
- **PR #9** — removed 3 truly unused dependencies (`cupertino_icons`, `permission_handler`,
  `smooth_page_indicator`; nothing imported them, no package depends on them) → smaller builds.
  Added the missing tests for `authErrorText` / `isCredentialError` (the login-cooldown rule).
- Audit findings recorded: the **edit-inventory form reset** item has no bug (walk-in form resets
  correctly, panels are re-created per open, approved events lock seats/prices).
- Every System Analytics Firestore query already has its index in `firestore.indexes.json` — so if
  QA-B1 still shows a banner on the Mac, it is a **rules/deploy** problem, and the banner names the
  exact block.

### Late-evening addendum (same session, PR #10)

CI started failing **only on the docs commit** — same test code that had just passed. That turned out to
expose two real bugs, not just flake:

1. **`BookmarkProvider._write` debounce used the injectable clock.** The 500 ms double-tap guard compared
   against the same clock the UI uses. Any clock that does not advance → every later tap on that event is
   silently dropped (Undo, swipe-to-remove dead). Now it measures real elapsed time.
2. **`SavedEventsScreen._remove` judged "past" with `DateTime.now()`** while the whole screen renders with
   the provider clock. A card shown as upcoming could take the "past" path (and the reverse). Now it uses
   `SavedEventsProvider.now`, and `toggleSaved` takes the same `now`.

Test hygiene: `SavedEventsScreen` now accepts an optional `clock` (same pattern as the providers) and the
widget test pins the screen **and** all three providers (Bookmark / Discovery / SavedEvents) to one fixed
10:00 PKT clock, so the suite no longer flips after 22:00 PKT.

**Lesson for the next session:** when a test fails only at certain hours, look for logic that mixes
`DateTime.now()` with an injected clock — the bug is usually in the app, not the test.

### Morning addendum (7 Dec 2026, PR #12)

**QA-B1 diagnostic upgraded.** The banner already named the failing block; the console now also prints the
Firestore work that block does and a one-line fix chosen from the error code:

```
System Analytics "Firebase usage" failed: permission-denied — Missing or insufficient permissions.
  query: counts: users/events/venues/auditLogs/supportChats/duties · stats (date) 14 days · ...
  fix: a Firestore RULE rejected this read — redeploy firestore.rules, and check the account is active
```

`SystemLogic.failureHint(code)` is pure and tested (`permission-denied` → rule, `failed-precondition` → index,
`unavailable`/`network` → connection, `resource-exhausted` → quota).

**Audit result — no code fix needed for QA-B1.** Every query the page runs is allowed for a Super Admin by
`firestore.rules`, and every composite index it needs is in `firestore.indexes.json`. So if the banner still
appears on the Mac, the deployed ruleset is stale: `firebase deploy --only firestore:rules,firestore:indexes`.

**Flake sweep.** Checked all 13 widget test files that use the real clock: only `saved_events_screen_test`
was date-sensitive (already fixed with a pinned 10:00 PKT clock). The rest use day-granularity offsets
(3–30 days), which cannot cross a boundary mid-test.

### Mac test-run findings (7 Dec 2026, PR #14)

The user ran `flutter test` on the Mac: **1596 passed, 23 failed** — while CI on the same commit was green.
Two separate things came out of it.

**1. A real timezone bug (fixed).** `TicketDetailScreen`, `MyTicketsScreen` and `BookingScreen` built their
providers without a `clock`, so `BookingViewProvider.now` / `MyTicketsProvider.now` used `DateTime.now()`.
The ticket fixtures are shifted whole days ahead (`test_clock.monthShift`), so `TicketLogic.badge()` said
**"Missed"** instead of "Confirmed" and the cancel window looked closed. CI only runs in **UTC** and the Mac
is **PKT (+5 h)**, so only one of the two timezones hit it. All three screens now take an optional `clock`
(same pattern as `SavedEventsScreen`) and the widget test pins `() => discoNow`.

**2. The remaining local failures were most likely parallel-state flake.** The Mac ran `flutter test` with
the **default parallelism**; CI always runs `--concurrency=1`. Many widget suites here share
`SharedPreferences` / fake-Firestore state per isolate, so parallel files can interfere.
→ **Always run the suite the way CI does:**
```
flutter test --concurrency=1
```

**3. `flutterfire` broke after the Mac reset.** It prints
`Can't load Kernel binary: Invalid kernel binary format version (expected 130, found 141)`.
The activated version (1.5.0) is the current one on pub.dev — this is a **stale Dart kernel cache**, not an
old version. Fix:
```
dart pub global deactivate flutterfire_cli
rm -rf ~/.pub-cache/global_packages/flutterfire_cli ~/.dart_tool
dart pub global activate flutterfire_cli
flutterfire --version
```
If it still fails, the Flutter SDK cache is the stale part:
```
flutter precache --universal
```
(Last resort: `rm -rf $(dirname $(dirname $(which flutter)))/bin/cache` then `flutter --version` again.)
Note `flutterfire configure` needs `firebase login` done first, and `~/bin`/`~/.pub-cache/bin` on PATH.

**4. The 5 `tap()` hit-test warnings (fixed in PR #16).** After the clock fix the Mac ran clean
(`+1664: All tests passed!`) but still printed 5 warnings like
`Warning: A call to tap() ... derived an Offset that would not hit test`. They were cosmetic — each tap
landed on the correct ancestor and the following assertion passed — but they made local output look red.
Cause: the label's centre sits under the sheet/menu decoration that owns it (e.g. `_RenderMenuItem` for the
`Weekly` / `This month` popup items, `_RenderDecoration` for `Select faculty` / `Select a reason` in the
bottom sheets). Fix: `test/helpers/tap_safely.dart` (`ensureVisible` + `pump`, then `tap(..., warnIfMissed: false)`)
used at the four call sites. `lifecycle_screens_test.dart` keeps its local `tapText` untouched except for
`warnIfMissed: false` — replacing the helper wholesale removed the pre-tap `settle(tester, 4)` that the
postpone form needs to enable its submit button, and `Postpone › phone: errors first, then venue + reason`
failed. Do not "simplify" that helper again.

---

## 13c. Session log — 12–14 Dec 2026 (PRs #19–#30)

Everything below is merged to `main` (`ce5341d` at the time of writing). CI `Flutter CI` (analyze
fatal-on-info + full test suite) is green on `main`; `E2E · Live project` runs on dispatch only.

### Errors that were invisible (PRs #22, #23)
`AppException.toString` dropped the underlying cause, so the analytics page just said "unknown".
Both layers now log the cause. **Rule for the future:** when a screen says "something went wrong",
read the console line first — the code is already there.

### System Analytics "unknown" (PR #28)
Root cause: Firestore returns `total` money fields as `num`, and the Dart model cast them to
`double`/`int`; the cast failure surfaced as `unknown`. Models now read `num` and convert.
Verified live, not just in tests.

### Rules deploy, parked (PRs #19, #20, #21, #27)
- The deployed ruleset is the **known-good 125,677-byte file** (`firestore.rules` in the repo).
  PR #21 reverted the experiment; do **not** re-apply the create/update split.
- A live deploy fails with **"Ruleset is too complex"** on the Firebase side. This is a
  platform-side regression (the same branch count compiled before; a sibling OSS project hit the
  identical error in the same week). **Do not keep retrying deploys** — the user's instruction was
  explicit. A Firebase Support ticket is open on his side; until it is answered the checked-in
  rules stay as they are.
- PR #27 made CI able to deploy rules with the Firebase-console key (no GCP IAM needed), so when
  the limit is lifted the deploy is one dispatch away.

### CI that talks to the real project (PRs #24, #25, #26)
`tool/e2e/` holds a doctor script, a live Firestore probe (runs as the QA bot), a Chrome E2E with
screenshots, and rules tests in the emulator. `tool/e2e/SECRETS.md` lists the four repository
secrets. Parsers are dependency-free (PR #25). The web Firebase app is chosen **by name**, not by
position (PR #26) — never parse `firebase_options.dart` by "first apiKey".

### iOS target (PR #29)
`ios/Platform :ios, '15.0'`. Local drift to 13.0 broke the build; the repo target is the source of
truth, and `tool/doctor_ios.sh --fix` repairs a drifted local copy. Do not "repair" the repo file
downwards.

### Super Admin Overview (PR #30)
The page the super admin lands on, rebuilt as an operations briefing:
- **System Health hero** — verdict pill (`All systems healthy` / *N things need a look*), glow +
  ribbon, four metrics (Users · active today, Events · live now, Revenue · live + cash, To review ·
  pending + change requests, amber once non-zero). Every number comes from `SuperOverviewProvider`
  (~18 reads per refresh, with a refresh button).
- **Event Workflow** — Waiting approval → Change requests → Live now → Support queue. Four tappable
  stages that **always** render (an operator should see the pipeline's shape before the first
  event exists); a one-line footnote replaces the old empty state when counts are not measured.
- **Firebase demoted** — a compact strip at the bottom (writes/storage vs the 20K/day and 1 GB
  Spark limits, `Details` → Analytics → Firebase, `Console` shortcut), no longer a card competing
  with the health block.
- Tokens only; hero metrics go 4-across → 2×2 under 620 px; pipeline goes row → grid under 640 px;
  entrances respect `disableAnimations`.
- Widget tests scroll the lazy page in order — a child scrolled out of a `ListView` is disposed, so
  assert *before* scrolling past it.

### Lints worth remembering
- The analyzer runs **fatal on info**. `prefer_initializing_formals` is satisfied by
  `required this._users` — the external parameter name is still `users:`, so call sites do not
  change. That is the repo-wide pattern (`AdminDashboardProvider`, `AnalyticsProvider`).
- A mixed-shape ternary (`List<T>` vs `List<List<T>>`) infers `Object`. Use separate branches.
- `if (cond) ...<T>[` is not valid in a collection literal; write `if (cond) ...[ ... ]`.

### Still open from this arc
1. **Rules live deploy** — parked on the Firebase Support ticket. Do not retry.
2. **§13 QA walkthrough** — the student/volunteer/organizer/admin flows are still unreported;
   QA-B1 now names any failing analytics query in its banner.
3. **Final Reply 3/3** — Android keystore + SHA-1/SHA-256, release APK/AAB, web `firebase deploy
   --only hosting`, iPhone signing (re-select Team), viva prep.
4. **API-key referrer restrictions** — the web key should be restricted to the hosting domains.

## 14. Pending list (tell him all of this when he asks "kya baaki hai")

1. QA walkthrough (Section 13). **QA-B1 code fix is done** — the page now names the failing query;
   read that banner on the Mac and act on it (index or rule).
2. Firebase Support ticket for the email-link empty apiKey (user action; guidance was given; the form needs his Google login).
2b. **Firestore rules live deploy — parked (Section 13c).** The deploy fails with "Ruleset is too
   complex" on Firebase's side; the checked-in 125,677-byte file is the known-good ruleset that is
   already live. Do not retry the deploy until the support ticket is answered.
2c. **API-key referrer restrictions** — the web key should be limited to the hosting domains.
3. **FINAL Reply 3/3 (only when he asks):** Android release keystore + `key.properties`, SHA-1/SHA-256 into Firebase,
   release APK/AAB build, web build + `firebase deploy --only hosting` (the web app), iPhone signing (re-select Team in Xcode),
   and viva preparation.
4. Re-layout checklist (postponed by the user).
5. Small polish items — **status (6 Dec 2026):**
   - ✅ gallery viewer (already complete: swipe, pinch/double-tap zoom, thumbnails, share, web ← → Esc)
   - ✅ BookingSteps indicator (already complete: 3 animated steps with connectors)
   - ✅ search badge (already complete: `SearchFilterState.activeCount`)
   - ✅ chart axes (already complete: f-labels, compact ticks, grid)
   - ✅ Dismissible debounce (saved events: `_removing` set, no double delete)
   - ✅ remove unused `flutter_timezone` (dropped from `pubspec.yaml` + `pubspec.lock`)
   - ✅ M32 unit suffix (already complete: `SettingField.format` → `20,000 seats`)
   - ✅ "Ticket(s)" wording (`Formatters.ticketCount` → `1 Ticket` / `3 Tickets`)
   - ✅ test hit-test warnings (CI is clean: no warnings in the suite)
   - ✅ **SavedLogic for non-IUB** — SOLVED: a *restricted* event (department/faculty event with
     `allowOutsiders = false`) saved by a student of another department used to show "Book Now" and then
     the booking screen refused. Now `SavedLogic.action` returns the new `SavedAction.restricted`
     ("Not for you", lock icon, greyed) — the same rule as `PricingCalculator.canBook`.
     Tested in `saved_logic_test.dart`.
   - ✅ **edit-inventory form reset** — every inventory screen checked (walk-in, refund, bookings,
     inventory): the walk-in form resets on "Issue another" (controllers cleared + `provider.reset()`,
     the tier is deliberately kept), refund/details panels are re-created per open, and event editing
     locks prices/seats once approved. No stale-form bug found.

---

## 15. Dead ends — do NOT retry

- Patching the Firebase Auth action URL/template (locked: `EMAIL_TEMPLATE_UPDATE_NOT_ALLOWED`). A client-side fix of `/__/auth/links` is impossible.
- Admin-SDK / Cloud Functions solutions (they need Blaze/server). Firebase Storage (Blaze-only).
- Google Maps (billing). Overpass API (unreliable). Public OSRM `router.project-osrm.org` (car only). Photon without a bbox.
- `RawAutocomplete` for the department field (rejected). ShellRoute for pushed pages (rejected).
- `device_info_plus` ≥12.4 (needs Xcode 26.1+; removed).
- Upgrading Flutter / migrating to `material_ui`.
- `npm i -g firebase-tools` / Homebrew on his Intel Mac (not available).

### Free map services that work (verified Oct 2026)
- Photon search: `https://photon.komoot.io/api/?q=&limit=&lang=en&bbox=minLon,minLat,maxLon,maxLat` (CORS *, GeoJSON, coordinates [lon, lat]).
  Reverse: `/reverse?lat=&lon=&limit=8&radius=0.5&lang=en` (filter out osm_key highway).
- Nominatim bounded: `viewbox=71.55,29.50,71.90,29.25&bounded=1`.
  - IUB Baghdad campus: 29.3790280, 71.7647072
  - S.E College Rd campus: 29.3982985, 71.6910248
  - UCET: 29.3757726, 71.7604940
- Routing: `https://routing.openstreetmap.de/routed-car|foot|bike/route/v1/driving/{lng,lat;lng,lat}?overview=full&geometries=polyline6&steps=true`.
- Tiles:
  - OSM `https://tile.openstreetmap.org/{z}/{x}/{y}.png`
  - Carto Voyager `https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png`
  - Esri World_Street_Map
  - Esri roads overlay `https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}`

---

## 16. Short history (for context)

1. The user first asked for module-by-module prompts. He then decided to build the **whole app in this one chat** instead.
2. Foundation (Parts 1–9) → Firebase CLI setup → modules 00B…M33 (M13 dropped) → web re-layouts → final rules tests →
   rules + indexes deployed → iOS fix (device_info_plus removed) → FYP proposal document.
3. Oct 27:
   - 18 change requests implemented (pending_changes #1–#18: free-text venue, refund note, custom-location directions,
     1 ticket per student with full data, batch from roll, reports fix, add-volunteer fix, ticket redesign, role ownership,
     privacy #11, "Developed by Ahmer Abid" credit, audience level #13, delete gate, walk-in history, avatar crop,
     verify-before-set-password, uniform home cards).
   - Then the QA round-1 fixes and the email-link fix (own action page + paste sheet).
4. Dec 6: the Mac was reset. The project was restored from a Drive zip (`unievent_360.zip`, Drive id `1zyM8VySr5uJ-3N8vQPk6SJGyR6GJSOwp`)
   and then pushed to GitHub. From now on GitHub is the source of truth.
