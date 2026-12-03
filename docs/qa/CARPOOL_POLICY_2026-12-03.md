# Carpool join and leave policy — 2026-12-03

## Scope and result

Previous policy: instant join until departure; unpaid passenger leave blocked in the final hour. New local policy: join only while departure is **more than five minutes away**; unpaid accepted passengers may leave until the driver starts, with an explicit **Late Cancellation** warning from exactly 15 minutes before departure onward. A passed departure does not trap an unpaid booking while the ride remains unstarted. Paid-booking, driver ownership, trip lifecycle, active-transport, seat and fare rules remain in force.

Changed Flutter files: `lib/models/carpool_ride.dart`, `lib/services/available_carpool_rides.dart`, `lib/pages/carpool_ride_detail_page.dart`, `lib/widgets/carpool_leave_confirmation.dart`. Discovery now expires a ride at its five-minute cutoff without waiting for a realtime event. Ride details disable joining and explain the cutoff. Joined passengers retain their detail and Home booking access when discovery closes. The leave dialog uses the requested copy and requires confirmation; the existing service RPC, busy guard and AppOverlay handle cancellation and feedback. Existing realtime ride/booking streams update seat count, driver passenger list, Home and history after backend changes.

## Backend package (not deployed)

Single incremental migration: `supabase/migrations/20261203000000_carpool_join_leave_window.sql`. It replaces only `public.join_carpool_ride(uuid, integer)` and `public.leave_carpool_ride(uuid)` without changing tables or historical rows. It uses `clock_timestamp()` with `timestamptz`, ride-first row locking, one seat per booking, the existing accepted/unpaid checks, atomic booking cancellation and seat restoration, and a single in-app driver notification on successful leave. A full ride reopens when a seat is released, but the join RPC still rejects it at or after the five-minute cutoff. Direct duplicate cancellation cannot restore a seat twice. Anonymous/public EXECUTE is revoked and authenticated EXECUTE retained. The existing `guard_carpool_active_booking` trigger from `20261126010000` remains the active transportation restriction. Existing join notifications and cancellation triggers were checked in the restored hosted schema; there is no existing leave notification trigger to duplicate this notice.

Deployment order: confirm project `hxrhegbxpigijevoxydj`, backup and restore path, and current signatures/notification columns/active-booking trigger; apply **only** this migration in one transaction after the previously deployed 20261125 lifecycle and 2026112601 guard; verify definitions, grants and no row-count changes; reload PostgREST schema if required; then roll out the compatible Flutter client. Server-first rollout is necessary because the new client exposes late leave while the current hosted RPC still rejects it. The old client remains conservative against the new RPC during a short transition.

Recovery: before deployment save `pg_get_functiondef` and grants for both existing RPCs and a current recoverable database backup. If the migration fails its transaction leaves both old functions intact. If later runtime checks find a regression, pause carpool writes and restore **only** the two prior function definitions and grants transactionally from the captured source, then verify seat counts and accepted bookings before resuming. Do not reset the database, replay old migrations, or delete bookings. Reverting to the old one-hour policy after users rely on the new policy has a user-facing compatibility cost and needs explicit review.

## Verification

- Flutter full suite: **114 passed**. Targeted tests cover the 3:00 PM examples, exact 2:45 and 2:55 boundaries including the preceding second, paid/unpaid and started states, discovery expiry, and confirmation dialog actions.
- Flutter analyzer: **zero errors**, 79 pre-existing warnings/info. iOS simulator build: passed.
- Isolated PostgreSQL 17, TCP disabled, disposable `khidma_07b_disposable_carpool_policy4`: migration and lifecycle SQL passed; exact timestamp comparison assertions passed. Concurrency suite passed for 8 parallel starts/completions, start-vs-leave, late leave, paid rejection, one notification, repeated leave, unauthorized leave, full-ride seat reuse, expired-unstarted leave, and join-vs-leave serialization.
- Both original `./run_driver.sh` and `./run_user.sh` built and launched current source on iPhone 17 and iPhone 17 Pro. Both were hot reloaded after the final UI extraction. Passenger detail on iPhone 17 Pro showed the active booking, seat count, leave action and a working non-late confirmation; **Keep seat** preserved the hosted booking. No hosted write was made and no external notification was sent.
- Hosted new-policy join/late leave, realtime driver notice, Home removal, restart persistence and two-user seat exchange are **not yet verified**: the incremental migration is not authorized for hosted application. Do not claim these scenarios passed from local tests or old hosted behavior.

## Notification limits

The in-app driver notification is inserted in the same transaction as a successful leave, with late-specific wording. A passenger 15-minute departure reminder is not implemented: the current app has an inbox/realtime table but no reliable scheduled delivery mechanism. A foreground-only timer would miss closed-app departures. No new scheduler or dependency was added.

The staged `create-payment` function remains untouched and undeployed. No hosted migration, Edge deployment, push or merge was performed in this task.
