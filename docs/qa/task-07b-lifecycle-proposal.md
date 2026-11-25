# Task 07B — approval required, no implementation applied

Read-only live metadata verified on 25 November 2026. No live records read or
mutated; no schema/RLS/function deployment. Existing edits and branches retained.

## Actual backend

- carpool_rides_status_check allows open, full, completed, cancelled only.
- carpool_bookings_status_check allows pending, accepted, rejected, cancelled only.
- payment_status allows unpaid, paid, independently of journey status.
- departure_at is timestamptz. No started_at/completed_at columns exist.
- join_carpool_ride locks ride then booking, requires status=open, future
  departure and sufficient seats, then inserts/updates an accepted booking.
- leave_carpool_ride locks booking then ride; rejects cancelled rides and paid
  bookings and applies the existing one-hour restriction. It does not guard an
  in-progress/completed ride. Notification triggers do not complete journeys.
- Mobile has join/leave/cancel, no start/complete operations. Admin currently
  lists ride status and raw ride details, not associated passenger statuses.
- Solo BookingService._advance uses driver ownership and expected-state filters;
  reuse that transition discipline and existing AppOverlay/StatusChip UI.
  Solo updates one row; carpool completion requires a multi-row transaction.

## Proposed minimal lifecycle (requires approval)

1. Extend ride check constraint with in_progress.
2. Extend booking check constraint with completed; accepted remains the seat
   allocation state during travel, while active journey derives from ride status.
3. Add start_carpool_ride RPC: authenticate assigned driver, lock ride, transition
   open/full → in_progress. Repeated start while in_progress is a no-op;
   cancelled/completed cannot restart. No seat, price or payment fields change.
4. Add complete_carpool_ride RPC: authenticate assigned driver, lock ride and
   associated bookings in consistent order, transition in_progress → completed
   and accepted passenger bookings → completed in ONE transaction. Repeated
   completion is a no-op; failures roll back all writes. Pending/rejected/
   cancelled bookings remain untouched. No payment, fare or earnings writes.
5. Join's existing locked status=open condition already blocks new joining after
   start. Preserve instant joining, seat allocation and fare formulas.
6. Modify leave RPC to acquire locks in the same ride-then-booking order, then
   validate the booking again. Explicitly restrict leave to open/full rides;
   preserve the existing paid-booking and one-hour checks. This new active-trip
   restriction is an explicit policy decision requiring approval, not assumed.
7. Restrict driver edit/cancel to pre-start states so they cannot overwrite a
   started/completed ride. The exact post-start cancellation behavior needs owner
   agreement; proposal is unavailable after start, not a new refund policy.
8. Review existing direct-update permissions before deployment: RPC checks alone
   do not prevent clients bypassing the lifecycle via broad table UPDATE rights.
   Any required RLS/grant/trigger hardening must be separately reviewed/approved;
   none is applied here. Do not describe the backend as secure until this closes.

Driver: Start trip on open/full; Complete trip on in_progress; disable duplicate
submission, show existing AppOverlay confirmation/success/error, keep history.
Passenger: hide Join after start, show ride's active journey status, retain
accepted seat and chat; show completed journey/history when completion commits.
Payment controls must remain compatible with completed bookings; journey
completion never implies payment success. Existing earnings aggregate paid
bookings and do not filter booking journey status, so no formula change proposed.

No new start-time window, minimum-passenger count, refund rule, fare change or
cancellation deadline is introduced. Decide post-start leave/cancel behavior
explicitly before implementation.

## Exact proposed file scope

Mobile repository /Users/macbook/Developer/fyptest:
- supabase/migrations/<new_timestamp>_carpool_trip_lifecycle.sql (new, NOT created/applied)
- lib/services/carpool_service.dart (start/complete RPC clients)
- lib/pages/carpool_ride_detail_page.dart (driver actions, passenger state/pay/chat)
- lib/pages/edit_carpool_ride_page.dart (pre-start edit eligibility)
- lib/pages/my_activity_page.dart (completed journey/history)
- lib/widgets/trip_ui.dart (reuse status/card components; only adjust if needed)
- test/carpool_service_test.dart; new lifecycle widget/backend tests.

Admin repository /Users/macbook/Developer/admin:
- app/Models/CarpoolRide.php (bookings relation)
- app/Models/CarpoolBooking.php (new read model if needed)
- app/Http/Controllers/Admin/CarpoolRideController.php (eager-load passenger rows)
- resources/views/admin/carpool-rides/show.blade.php (journey and passenger statuses)
- tests/Feature/Admin/TransportDisplayTest.php (consistent status fixtures)

Existing join/leave definitions are in
supabase/migrations/20261119000000_instant_carpool_join.sql; use a NEW migration,
not a silent rewrite of an already deployed migration. Existing records remain
unchanged during schema extension; no historical completed-ride backfill assumed.

Rollback: disable new UI actions first; preserve expanded constraints while any
in_progress/completed-booking rows exist. Do not remap or delete those rows to
force old constraints back. Restore compatible RPC definitions only after
reviewing active records. Full constraint rollback requires a separate approved
reconciliation plan. Migration execution/deployment stays separately authorized.

## Executed checks and limitations

PASS: read-only inspection of live columns, check constraints, RPC definitions
and triggers. PASS: 9 existing carpool/discovery/time tests. Flutter analyze:
48 warnings/info, zero errors. No additional tools installed.
NOT RUN: proposed start/complete transition tests, concurrency, simulator
lifecycle and new admin passenger display — no implementation exists yet.
Prior Task 07 results are not represented as tests of this new lifecycle.

Approval requested: two status extensions, transactional start/complete RPCs,
leave lock-order/state guards, pre-start-only edit/cancel eligibility, and the
listed application/test changes. Any backend authorization hardening discovered
must be presented explicitly before execution. No payment/earnings modification.
