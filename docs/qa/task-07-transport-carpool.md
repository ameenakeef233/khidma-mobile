# Task 07 — transportation and carpool

Status: confirmed scoped defects fixed locally; lifecycle verification PARTIAL.
Not a claim that every requested scenario or complete carpool functionality passes.
Both repositories remain on codex/khidma-quality-audit; no commit/push/deployment.
Task 01 and existing edits are retained. Tasks 02–06 remain postponed.

## Confirmed defects and changes

1. Passenger discovery queried only status=open. The simulator showed a September
   departure in November. lib/services/carpool_service.dart:49 now wraps discovery
   with lib/services/available_carpool_rides.dart:7. It excludes departures at or
   before now and unavailable seats, and schedules expiry without needing a new
   realtime database event. Source errors propagate; cancellation clears timers.
   Historical streams and database records are untouched.
2. Driver history was labelled Available rides. lib/pages/transportpage.dart:1736
   now says My rides and describes history; it continues to show historical rows.
3. Card showed 6:42 PM but detail showed 10:42 AM for the same ride. Detail now
   uses the shared local-time formatter at
   lib/pages/carpool_ride_detail_page.dart:202. Edit initializes local time at
   lib/pages/edit_carpool_ride_page.dart:56. Stored UTC is unchanged.
4. lib/widgets/trip_ui.dart:10 uses English month abbreviations; line 305 uses
   Full / seats available instead of Malay availability text. Broader English-only
   conversion of all transportation UI is incomplete and is not claimed.
5. Admin lists used nonexistent fields/relations (destination, price,
   pickup_location, user, driver.profile). Two regression tests FAILED before fix.
   app/Models/CarpoolRide.php:11 and TransportBooking.php:10 now relate driver/rider
   directly to profiles. Controllers eager-load those relations. The two index
   Blade views use destination_name, pickup_name, price_per_seat and seats_remaining
   / total_seats; price is explicitly labelled per seat. Both tests now PASS.

## Executed evidence

| Scenario | Mode | Result |
|---|---|---|
| Past ride visible before fix, absent after fix | iOS Simulator, same test passenger | PASS regression |
| Upcoming ride still discoverable | iOS Simulator, driver posts then passenger discovers | PASS |
| Pickup/destination autocomplete and automatic fare | Simulator + existing Google API | PASS |
| Departure date/time picker; 3 seats; post success overlay | Simulator | PASS |
| One-seat instant join; 3→2 available seats | Simulator + shared test backend | PASS |
| Passenger chat text submission/display | Simulator | PASS; recipient realtime not verified |
| Passenger leave; 2→3 available seats | Simulator + shared test backend | PASS |
| Driver cancellation; cancelled row retained in My rides | Simulator | PASS |
| Card/detail time after final rebuild | Simulator | PASS, both 25 Nov 6:42 PM |
| Restart after posting | Simulator | FAIL seamless recovery: returns to Login; posted row returns after sign-in |
| Past/current/future/timezone filtering; expiry without event | Isolated Flutter stream tests | PASS |
| Seat/status event filtering, error propagation and recovery | Isolated stream fixtures | PASS, not live offline proof |
| Actual service one-seat RPC payload, rejection, leave and UTC insert | Mock HTTP | PASS, not database concurrency proof |
| UTC-to-local formatting, noon/midnight and English months | Unit tests | PASS |
| Admin transport/carpool names, destinations, price/seats and detail values | SQLite feature fixtures | PASS after two pre-fix failures |

Final verification: Flutter **21/21 tests PASS**. Analyzer **48 warnings/info,
zero errors**, unchanged total from baseline. Laravel full suite **41/41 PASS,
357 assertions**, including Task 01 authorization regressions. Final iOS debug
simulator build PASS; existing Google Maps Swift Package Manager warning remains.
Mobile git diff --check passes. No tools or dependencies installed.

## Data consistency

Designated synthetic ride: dd739a72-766d-40bf-8da5-1e889d96dd27,
notes “KHIDMA QA TASK07 - synthetic ride”. Read-only database query verified
pickup/destination, three seats, price_per_seat=6.32 and
2026-11-25 10:42:00+00, corresponding to the Malaysian 6:42 PM display.
After testing, passenger left and driver cancelled through the app. No rows were
removed; synthetic chat and cancelled booking/history remain. No payment occurred.

Mobile displayed trip total RM18.95 and RM6.32 per seat: three rounded seats sum
to RM18.96. Existing rounding behavior is recorded, not changed. Admin per-seat
price now uses the same underlying field. Admin detail screens expose raw stored
attributes (including UTC timestamps), so their date presentation is not yet
normalized to the mobile display. Carpool service does not store route distance
on creation, preventing direct persisted-distance comparison. Live admin browser
cross-system updates were NOT RUN; isolated view checks are not a substitute.

## Remaining issues and limitations

- BLOCKED by missing implemented flow: no carpool start/complete action was found
  in the reviewed service/detail page. Defining transitions and passenger outcome
  requires a specific lifecycle proposal/approval; no new status or schema added.
- NOT RUN: concurrent final-seat joins, two-device chat delivery, driver live GPS,
  offline reconnect, active passenger booking restart, full booking-history UI,
  cancellation with active/paid passengers, and full-seat driver cancellation.
- Driver cancellation currently shown only for open rides; full-ride behavior
  needs confirmation before changing business rules. Cancelled ride vs accepted
  passenger booking consistency also needs an isolated lifecycle test.
- Seamless session restoration remains deficient: app boot always selects Login.
  No auth-architecture change was made in this scoped fix.
- Existing UI hides solo booking form during an active trip (previous audit PASS),
  but server-side prevention of competing bookings is not proven; concurrent
  sessions and stale realtime snapshots remain a risk. Basic solo lifecycle was
  not unnecessarily repeated. Private is not a distinct mode in reviewed UI.
- Existing one-hour leave restriction remains unchanged. UI requests one seat,
  but RPC accepts a seat-count argument; server-wide one-seat enforcement is not
  established and would require approved backend work.
- Editing carpool currently initializes destination coordinates to 0,0 and changes
  total seats without reconciling remaining seats. Requires dedicated regression
  and careful booking/price policy review; not silently changed here.
- Simulator scroll automation repeatedly failed with noWindowsAvailable; one
  screen capture failed then recovered. Manual scroll-dependent coverage is not
  marked PASS. No permission/network/device settings were weakened.

## Diff scope and next action

Mobile Task 07: five existing files changed (carpool service, transport page,
carpool detail/edit, trip_ui), one new discovery stream helper, three new test
files and this report. Earlier auth fixes remain separate existing work.
Admin Task 07: two models, two controllers, two index views, one new feature test.
No fare formulas, payment implementation, migrations, RLS, AGENTS.md or lockfiles
changed. No destructive database operations, real payments or other audit tasks.

Recommended next action: approve a precise carpool lifecycle specification for
start/completion, full/cancelled rides and passenger outcomes, then test those
transitions and concurrency in an isolated database. Outstanding NOT RUN scenarios
must be completed before declaring Task 07 fully verified.
