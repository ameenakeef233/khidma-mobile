# KHIDMA FYP Project Guide

## Project purpose

KHIDMA is a Flutter final-year-project application for campus-oriented student
services. The current prototype exposes transport, delivery, marketplace, and
profile entry points behind simple login and registration screens.

## Current architecture

- The app is a small Flutter Material 3 application.
- `lib/main.dart` is the entry point. It runs `KhidmaApp`, whose home screen is
  `LoginPage`.
- Screens are stateless widgets and currently contain their own presentation
  and navigation logic.
- There is no state-management layer, domain/model layer, repository layer, or
  backend/API integration yet.
- Navigation uses `Navigator` and `MaterialPageRoute`; the project does not
  define named routes or use a routing package.

## Folder structure

```text
lib/
  main.dart                 # App bootstrap, MaterialApp theme, initial screen
  pages/
    loginpage.dart          # Login UI; opens registration or replaces with Home
    registerpage.dart       # Registration UI; replaces with Home
    homepage.dart           # Service hub; opens feature screens
    transportpage.dart      # Transport-service placeholder UI
    deliverypage.dart       # Delivery-service placeholder UI
    marketplacepage.dart    # Marketplace placeholder UI
    profilepage.dart        # Profile placeholder UI
assets/
  images/logo.png           # Existing image asset (not currently registered)
test/
  widget_test.dart          # Legacy starter counter test; needs updating when tests are worked on
android/, ios/, web/, macos/, windows/, linux/  # Flutter platform runners
```

## Coding conventions

- Use Flutter/Dart conventions and the lint configuration in
  `analysis_options.yaml` (`flutter_lints`).
- Keep UI copy and identifiers consistent with the `KHIDMA` brand.
- Use `const` widgets and constructors where practical, matching the existing
  code style.
- Keep screen widgets in `lib/pages/` until a deliberate architectural
  refactor is requested.
- Prefer small, focused changes. Add imports only when they are used.
- When adding assets, register them in `pubspec.yaml` before using
  `Image.asset`.

## Important existing services and flows

- **Authentication flow (UI-only):** Login and registration currently navigate
  directly to `HomePage`; no credentials are validated or persisted.
- **Service hub:** Home offers Transport, Delivery, Marketplace, and Profile
  buttons and pushes each corresponding page.
- **Feature pages:** Transport, Delivery, and Marketplace actions are visual
  placeholders. Profile contains placeholder name/email and no-op edit,
  history, and logout actions.
- **Backend services:** None are integrated. Do not assume Firebase, REST,
  Supabase, or local persistence already exists.

## Important dependencies

- `flutter` (SDK): Flutter framework.
- `cupertino_icons`: iOS-style icons.
- `flutter_test` (SDK): test framework.
- `flutter_lints`: static-analysis lint rules.

No networking, authentication, database, or state-management package is
currently declared.

## Change-safety rules

- Do not modify unrelated files, generated platform files, lockfiles, or build
  outputs unless the requested change specifically requires it.
- Do not rebuild the project from scratch or replace the existing screen
  structure without explicit approval.
- Preserve the current screen set, app entry point, Material 3 theme, and
  navigation behavior unless the task explicitly asks to change them.
- Preserve the current Login → Home, Login → Register, Register → Home, and
  Home → service-screen flows when extending functionality.
- Before introducing a dependency, confirm it is necessary for the requested
  work and update `pubspec.yaml` only as part of that scoped change.
- Keep platform identifiers and configuration unchanged unless specifically
  requested.
- Update or add tests whenever behavior is intentionally changed; do not treat
  the current starter counter test as valid coverage for the KHIDMA UI.
