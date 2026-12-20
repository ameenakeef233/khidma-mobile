# Trip pickup and iPhone rollout — 14 December 2026

The user requested deployment of the trip/UI changes and installation on the paired physical iPhone for testing.

Deployed only `20261214000000_trip_pickup_and_self_job_guard.sql` to the existing Supabase project. SHA-256: `3d6c87720f2f53a2cb6edcc11ec01244435967f4fd66ca61b17b25331e5778af`. Do not replay this migration.

The migration adds persisted pickup phases and database guards against self-assigned solo/delivery jobs. Existing booking status values remain compatible with activity, payments and Radar. The app uses Head to pickup → Confirm pickup → Head to destination → Drop off. Drop off completes the trip independently of payment.

A fresh private public-schema/data backup and rollout evidence are in `/private/tmp/khidma-trip-release-20261214/`. Postflight verified all 45 existing public-table data digests (excluding the new default column), all existing function definitions, RLS policies and table grants were preserved. The new column, constraints, triggers and private helper privileges were verified. PostgREST schema reload was requested.

Before rollout, all 253 Flutter tests and 12 local database assertions passed. The final scoped regression set passed 27 tests. Analyzer had no compilation errors, with existing lint warnings remaining.

Built and installed signed release **1.0.0 (6)** using the existing `dart_defines.json`, bundle ID, team and provisioning settings. Existing demo/Quick Login/Campus flags were preserved. Deep/strict codesign verification passed with keychain access; the profile includes the paired iPhone and expires 20 December 2026 at 05:56:41 UTC. CoreDevice confirmed build 6 replaced installed build 5 without uninstalling or clearing app data. No platform configuration, dependency, lockfile or user-owned launch script was changed.

Automatic launch was refused because the iPhone screen was locked. The user can unlock the phone and open the existing Fyptest/KHIDMA icon to test. No completed device launch or manual end-to-end trip is claimed.
