# UniEvent 360

University event management and QR ticketing app for **The Islamia University of Bahawalpur (IUB)**, built with Flutter and Firebase.

## Repository layout

- [`project_code/`](project_code/) — complete Flutter application, platform projects, Firebase configuration/rules, tests and developer tools.
- [`docs/SRS/`](docs/SRS/) — Software Requirements Specification (SRS), DOCX and Markdown.
- [`docs/SDD/`](docs/SDD/) — Software Design Document (SDD).
- [`docs/Other/`](docs/Other/) — other legacy project documents.

## Run the app

From the repository root:

```bash
cd project_code
flutter pub get
# Configure Firebase as needed, then:
flutter run --dart-define-from-file=env.json
```

To run tests and analysis, from `project_code/` run:

```bash
flutter analyze
flutter test --concurrency=1
```

More project notes and quality/security checklists remain in the repository root.
