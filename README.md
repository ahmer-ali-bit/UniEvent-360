# UniEvent 360

University event management and QR ticketing app for **The Islamia University of Bahawalpur (IUB)**.
Built with **Flutter** (Android, iOS, Web) and **Firebase (free Spark plan)**.

> Final Year Project · BS Information Technology · Department of IT, IUB
> **Developer:** Ahmer Ali (S23BINFT1M01017) · **Supervisor:** Sir Wahaj Ali

---

## Features

- IUB email sign-up with email verification and password reset
- Five roles: **Student, Volunteer, Organizer, Admin, Super Admin**
- Department / faculty / university-level events with an admin approval flow
- Event creation with venue map picker (OpenStreetMap, no billing)
- Seat booking with secure payment verification (sandbox, live manual verify, offline)
- Encrypted, signed QR tickets with volunteer scanner and live attendance
- Organizer reports, admin dashboards and system analytics
- Notifications, saved events, reviews, gallery, audit log
- Responsive phone, tablet and web layouts with smooth animations

## Tech Stack

| Layer | Technology |
|---|---|
| App | Flutter, Dart, Provider, go_router |
| Backend | Firebase Auth, Cloud Firestore, Firebase Hosting (Spark plan) |
| Images | Cloudinary (free unsigned upload) |
| Maps | flutter_map + OpenStreetMap / Photon |
| Testing | flutter_test, mocktail, fake_cloud_firestore, Firestore emulator |

## Project Structure

```
lib/
  core/        config, theme, widgets, router, utils
  features/    auth, events, booking, tickets, scanner, approvals, users, ...
test/          unit + widget tests
tool/          setup scripts and Firestore rules tests
hosting/       email action page (Firebase Hosting)
firestore.rules, firestore.indexes.json
```

## Getting Started

1. **Clone and install packages**
   ```bash
   git clone https://github.com/ahmer-ali-bit/UniEvent-360.git
   cd UniEvent-360
   flutter pub get
   ```
2. **Connect Firebase** (creates `lib/firebase_options.dart` and platform configs)
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure --platforms=android,ios,web
   ```
3. **Create `env.json`** from `env.example.json` and fill in your own values.
4. **Run**
   ```bash
   flutter run --dart-define-from-file=env.json
   ```

## Testing

```bash
flutter analyze
flutter test --concurrency=1
```

## Security Notes

- `env.json` and Firebase config files are **not** committed.
- Firestore access is default-deny and enforced by `firestore.rules` (role and scope based).
- Student self-signup profiles and roll-number locks require a verified IUB email.
- Organizers cannot write venue schedule locks; approval decisions re-check and reserve them.
- Payout-account writes are restricted to the owner and validated; active users can read them for payment.
- Paid bookings can never be confirmed by the client itself.
- See [SECURITY.md](SECURITY.md) for the tested controls and known client-only limitations. This project is not a substitute for a professional security review.

---

© 2026 Ahmer Ali · The Islamia University of Bahawalpur