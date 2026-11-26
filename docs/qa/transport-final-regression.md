# Transportation final regression (Fix 10)

Baseline f5b7c78: user ran 53 Flutter tests successfully; analyzer 47 issues, no errors. Fix 10 adds two overlay tests; execution pending.

## Local automated gates
- flutter test test/transport_overlay_regression_test.dart
- flutter test (expected 55)
- flutter analyze (zero errors, no increase over 47 issues)
- flutter build ios --simulator --debug --dart-define-from-file=dart_defines.json
- git diff --check
- Prior isolated SQL results: lifecycle 22, active guard 8, concurrency 3; driver cancellation 31. These were synthetic schema tests, not hosted verification.

## Manual acceptance (not yet run for final revision)
Use dedicated QA accounts and simulated locations; no real payment, payout, SOS or email.
1. Solo: request, accept, start, complete; verify active card replaces all booking controls, correct route/ETA, history, single completion popup.
2. Solo cancellation: finding/accepted only; verify booking controls return and no stale map.
3. Carpool: post, edit empty ride, join one seat, notes-only edit after join, leave outside lock window, start and complete; verify fixed fare, seat counts, history, chat and unpaid status.
4. Recovery: restart with active booking, switch tabs, disconnect/reconnect, verify no new booking controls before state confirmed.
5. Realtime: two devices, moving GPS, pickup-to-destination target switch, text/image chat, error handling.
6. Visual: narrow screen, keyboard, loading/error/success overlays, no repeated confirmation dialogs.
7. Verify no unrelated delivery, marketplace or navigation regression.

## Deployment blockers
Do not push pending migrations to hosted Supabase as part of this regression. Carpool lifecycle and cross-mode guard require isolated staging with actual schema and RLS before hosted acceptance. Driver cancellation Fix 04 is deferred until payment synchronization; existing direct cancellation path remains. Carpool live map tracking is not equivalent to solo tracking. Actual GPS, reconnect, duplicate completion events and session refresh require manual verification. Security hardening remains a later module. Do not mark production-ready based on mock tests or synthetic SQL.
