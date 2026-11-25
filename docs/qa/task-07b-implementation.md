# Task 07B — local implementation and validation

25 November 2026. Supersedes the earlier inspection/proposal report for implementation status.
Local implementation is complete. Shared/live backend integration is NOT deployed or verified.
Both repositories remain on `codex/khidma-quality-audit`. No commit, push, merge,
AGENTS.md update, live data mutation, live migration, RLS change or deployment occurred.

## Implemented lifecycle

- Ride: `open`/`full` → `in_progress` → `completed`. No minimum passenger count or start-time window.
- Start keeps accepted bookings accepted. Passenger journey status derives from the ride.
- Completion changes all accepted bookings to completed in the same database transaction as the ride.
  Pending, rejected and cancelled bookings remain unchanged. Payment, fares and seats are untouched.
- Repeated start while in progress and repeated completion are no-ops. Cancelled/completed rides cannot restart.
- Join's existing locked open-state guard rejects joining after start. Leave now locks ride before booking,
  validates both again, and permits only open/full rides; paid-booking and one-hour restrictions remain.
- Ordinary driver edit/cancel retains the existing open-only eligibility, with driver/status filters on the
  write to reject stale screens racing with start. Full-ride edit/cancel eligibility is not broadened.

## Migration and changed files

Paths below are relative to the specified repository. Line references point to the implementation.

Mobile `/Users/macbook/Developer/fyptest`:

| File | Relevant location / purpose |
|---|---|
| `supabase/migrations/20261125000000_carpool_trip_lifecycle.sql` | 4 status constraints; 11 start RPC; 26 completion RPC; 44 replacement leave RPC; 103 execution grants |
| `lib/models/carpool_ride.dart` | 32 eligibility and derived passenger journey status |
| `lib/services/carpool_service.dart` | 97 start/complete RPC calls; 112/129 guarded cancel/edit |
| `lib/pages/carpool_ride_detail_page.dart` | 37 confirmation/busy/error handling; 305 driver actions; 483 completed passenger inclusion; 660 passenger journey/pay/chat |
| `lib/pages/my_activity_page.dart` | 132 injectable carpool history tab; 147 realtime ride status; completed bookings use existing Past grouping |
| `lib/pages/transportpage.dart` | 1756 passenger's accepted journey remains accessible separately from discovery |
| `test/carpool_service_test.dart` | RPC contracts, error propagation, guarded cancellation, existing join/create tests |
| `test/carpool_lifecycle_test.dart` | Eligibility, driver lifecycle UI, completed passenger UI, realtime history fixtures |
| `test/sql/carpool_lifecycle.sql` | Isolated fixture guard, real migration, 22 assertions including rollback and permissions |
| `test/sql/carpool_concurrency.py` | Fixed local socket + data-directory guard; simultaneous requests and leave/start race |
| `docs/qa/task-07b-implementation.md` | This implementation/test/deployment record |

Admin `/Users/macbook/Developer/admin`:

| File | Relevant location / purpose |
|---|---|
| `app/Models/CarpoolBooking.php` | 8 read model; 15 rider relationship |
| `app/Models/CarpoolRide.php` | 15 bookings relationship |
| `app/Http/Controllers/Admin/CarpoolRideController.php` | 20 eager-load passenger bookings/profiles |
| `resources/views/admin/carpool-rides/show.blade.php` | 34 passenger rows with separate booking, journey and payment status |
| `tests/Feature/Admin/TransportDisplayTest.php` | 51 active/completed passenger display regression |

Previously deployed migration `20261119000000_instant_carpool_join.sql` was not changed.
No historical backfill, timestamp columns or financial schema changes were added.

## UI behavior

Driver sees Start Trip for open/full, Complete Trip for in-progress, and neither after completion.
Confirmation, AppOverlay loading/success/error feedback and a busy guard prevent repeated submissions.
Passenger sees the active journey, retains chat and payment controls, cannot join/leave after start,
and sees completed information in detail/history. Driver passenger lists retain completed bookings
and their existing cash-payment controls. Completed journeys do not continue the live location card.
Legacy pending bookings are labelled pending, rather than incorrectly confirmed.
English text is used for the changed carpool UI; other modules were not translated or redesigned.

## Executed verification

| Check | Result |
|---|---|
| Complete Flutter suite | PASS — 29 tests |
| Complete Laravel suite, SQLite `:memory:` | PASS — 42 tests, 368 assertions; includes affected admin tests and Task 01 authorization regression |
| PostgreSQL 17.11 local fixture assertions | PASS — 22 assertions using the actual new migration |
| PostgreSQL concurrency/policy scenarios | PASS — 3 scenario groups |
| Final iOS Simulator debug build | PASS — `build/ios/iphonesimulator/Runner.app` |
| Flutter analyze | FAIL quality gate/non-zero exit: 48 existing warning/info findings; zero errors and no new finding compared with the pre-change baseline |
| Mobile diff whitespace check | PASS |
| Admin full diff whitespace check | FAIL — pre-existing MarketplaceListingController.php:51 trailing whitespace, preserved as unrelated user work |
| Interactive simulator start/complete against hosted Supabase | NOT RUN — new RPCs are intentionally not deployed; widget tests and simulator build are not a substitute for this |
| Live payment, payout, refund, RLS and deployed notification integration | NOT RUN, outside this task's authorized testing boundary |

Flutter: `flutter test --no-pub`, `flutter analyze --no-pub`,
`flutter build ios --simulator --debug --no-pub`, using the existing SDK.
Laravel: `APP_ENV=testing DB_CONNECTION=sqlite DB_DATABASE=:memory: DB_URL='' CACHE_STORE=array SESSION_DRIVER=array MAIL_MAILER=array QUEUE_CONNECTION=sync LOG_CHANNEL=stderr VIEW_COMPILED_PATH=/private/tmp php vendor/bin/phpunit --do-not-cache-result`.

Evidence logs: `/private/tmp/task07b-all-tests.log`, `/private/tmp/task07b-final-analyze.log`,
`/private/tmp/task07b-final-build.log`, `/private/tmp/task07b-postgres-final.log`.
Concurrency script printed all three PASS results in the execution transcript.

## Database transaction evidence and limits

PostgreSQL cluster: `/private/tmp/khidma-07b-pg-data`; socket:
`/private/tmp/khidma-07b-pg-socket`, port 55437, `listen_addresses=''` (TCP disabled).
Databases `khidma_07b_disposable` and `khidma_07b_disposable_final` contain synthetic fixtures only.
The server was stopped after testing. Homebrew's default cluster was not started or used.

- Start open/full and repeat start passed. Complete/repeat complete passed.
- Two accepted bookings (one paid, one unpaid) completed together; other statuses stayed unchanged.
- A BEFORE UPDATE failure on the final ride write occurred after passenger updates: the whole RPC
  rolled back, leaving the ride in progress and both passengers accepted.
- Eight simultaneous starts followed by eight simultaneous completions generated exactly two ride
  row updates and one passenger row update, counted by disposable test-only audit triggers.
- A leave request waited on a concurrent start's lock, then rejected without a deadlock or lost seat.
- Paid and one-hour leave restrictions passed; valid pre-start leave on a full ride restored its seat.
- Anonymous grants are absent, authenticated grants present, non-driver and unauthenticated calls reject.

These are real PostgreSQL tests, not mocked transaction claims. Fixtures use the required table fields,
constraints and a synthetic auth.uid function, not a full replica of Supabase JWT/RLS, production
notifications or all production triggers. Those integrations remain deployment prerequisites.

## Payment and admin compatibility

No payment service, callback, earnings, withdrawal, fare formula or stored-price implementation changed.
The carpool callback updates payment fields only; earnings sum paid bookings without a journey-status
filter. Chat is keyed by booking ID and has no service-level accepted-only filter. UI accepted-only
filters now include completed bookings, preserving Pay now, cash marking and chat controls.
Admin shows accepted + in progress during travel, then completed + unchanged unpaid/paid afterward.
The existing payment security and broad authorization findings remain unresolved by this work.

## Remaining risks and deployment prerequisites

- Existing direct table-write permissions/RLS can bypass RPC lifecycle guards. RPC owner checks alone
  do not make production deployment secure. Review/fix those postponed authorization dependencies
  through separate approval; no policies were silently changed here.
- Full-ride cancellation, cancellation with paid passengers, and editing seats/prices with existing
  passengers remain policy questions. Existing open-only editing/cancellation was not broadened.
- Historical accepted bookings on already completed rides are not backfilled; their old booking-based
  history grouping may remain inconsistent. Reconciliation needs separate approval.
- Verify deployed metadata still matches the inspected constraints, function signatures and triggers;
  verify realtime access/publication and chat/payment access for completed bookings in staging.
- Deploy migration before enabling these application actions. Old apps cannot display every new state
  correctly; coordinate mobile/admin rollout. Current local buttons will report an RPC error against a
  backend where this migration has not been deployed.
- Simulator build warns that google_maps_flutter_ios lacks Swift Package Manager support; existing issue.

## Tools, preservation and rollback

Installed PostgreSQL 17.11_1 via existing Homebrew for meaningful isolated transaction/concurrency tests.
Homebrew installed icu4c@79, openssl@4, krb5, json-c, libunistring and gettext; upgraded ca-certificates
and lz4; replaced the linked OpenSSL version. No Flutter/Laravel project dependency or lockfile changed.
Laravel's complete suite passed after installation. No background login service was enabled.

Task-only diff: 11 mobile/report files (5 new, 6 modified) and 5 admin files (1 new, 4 modified).
The full Git diff also includes older audit/user edits; those are not attributed to Task 07B.
Selected auth, Task 01, unrelated marketplace, and previous timezone fixes were compared byte-for-byte
against `/private/tmp/khidma-07b-start` and preserved. AGENTS.md and financial files are unchanged.

Rollback before deployment: remove/revert only the listed Task 07B hunks against the checkpoint, keeping
older edits. After deployment: disable new UI actions first; keep expanded constraints and compatible
RPCs while new-state records exist. Never remap/delete completed or in-progress records to force old
constraints back. Full database rollback requires confirming zero new-state rows and a separately
reviewed restoration of the old leave definition; otherwise prefer a forward fix. Do not re-run the old
migration wholesale because it contains a pending-booking backfill.

Shared Supabase migration/application rollout requires separate approval. Task 07C was not started.
