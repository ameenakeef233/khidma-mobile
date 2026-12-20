> **Latest navigation — 13 December 2026:** Community replaces Inbox in the fourth tab for both personas. Inbox moves to message actions, and Transport has a new discovery layout. See [the current Community/Transport report](COMMUNITY_TRANSPORT_2026-12-13.md). Earlier tab placements below are historical.

# Approved navigation and destination journeys — 12 December 2026

This supersedes the shared Market/Community tab layout in `SHARED_NAVIGATION_2026-12-12.md`. The user's latest reference explicitly replaces that layout.

| Position | Normal mode | Driver mode |
| --- | --- | --- |
| 1 | Home | Dashboard |
| 2 | Transport | Jobs |
| 3 | Marketplace | Earnings |
| 4 | Inbox | Inbox |
| 5 | Profile | Profile |

Community and Explore remain reachable from Home/Dashboard. Driver purchasing remains reachable through Home's marketplace cards and the Jobs shopping link. Existing persona restrictions, account switching, job handovers, assignment notices, notifications and ownership guards are retained.

Normal Home leads with destination autocomplete. Search uses the Jasin area as a bias, without requiring GPS. After selection the read-only destination matcher checks open rides with seats, departure more than five minutes away and within the next 24 hours, excludes the account's own rides, and ranks exact Haversine drop-off distance within 1 km, departure time and fare. It does not match by place-name text or reserve a seat automatically. Candidate reads use geographic bounds plus exact distance filtering; results are capped at 100 candidates. The recommendation sheet explains the time/radius limits and asks passengers to review pickup points.

Matching seats lead to a separate Carpool page, with an explicit solo alternative. No matches lead directly to Solo with the selected destination retained. Search failure keeps the destination and offers retry/solo; it does not pretend the result was empty. Request generations prevent delayed results from redirecting an edited search.

Transport is a hub for Solo and Carpool. A shared journey gate recovers active solo/carpooled journeys before exposing another booking form, blocks safely on recovery errors, and skips terminal carpool parents. The separate Carpool page supports destination filtering, next-day/any-upcoming windows, live seat changes, retry, ride detail review and solo fallback with the destination intact. Existing atomic join, payment/chat and lifecycle operations remain authoritative.

Solo retains the map, pin placement, scheduling, live driver tracking and active-trip controls. GPS can prefill pickup while manual search works without location permission. The selected Home destination is preserved. A separate review sheet shows pickup, destination, time, distance and estimated fare before the booking write. ASAP uses confirmation time; elapsed scheduled times require reselection. Failed routes clear stale estimates and offer retry. Pickup-time controls and estimates accommodate enlarged text; route/form colors follow KHIDMA's espresso, cream and terracotta palette.

Home features a prominent Live Radar card and Community entry, plus live marketplace photo cards showing only available listings, price, category, location and deal method. Cards open the actual listing details. Empty/error/retry states and image fallbacks are included. Earnings is now a dedicated driver tab with refresh and a working wallet/withdrawal route to Profile.

Dashboard owns assignment-aware location broadcasting for all three job types while the other tabs remain available. The embedded Jobs page disables its own broadcaster to avoid a second tab-level sender. Standalone Jobs keeps its existing tracking. No active assignment means no broadcasting.

## Verification

- Final full Flutter suite with the app configuration: **215 tests passed**.
- Additional navigation and return-path checks with Connected Campus disabled: **6 tests passed**.
- Focused journey/navigation/dashboard suite: **38 tests passed** before final presentation adjustments; the final full suite includes these checks.
- Tests cover actual autocomplete selection without GPS, nearby/time/seat/ownership matching and read-only queries, explicit carpool/solo choices, failure/retry and stale request suppression, active journey recovery, live last-seat removal, retained destination fallback, Marketplace routing/sold exclusion/retry/large text, solo review confirmation, and driver tracking for delivery/carpool without visiting Jobs.
- Static analysis completed with **no errors**. Existing repository warning/info diagnostics remain; the new destination, Carpool, hub, review, journey-gate and Home search/listing files have no diagnostics.
- Final iOS simulator debug build succeeded. Installed/launched on the existing iPhone 17 Pro, 17e and 17 simulators without clearing sessions; inspected final Normal Home and Driver Dashboard screenshots, including the compact 17e layout.
- `git diff --check` passed. Dependency/lockfile/platform files are unchanged. Handover migration SHA-256 remains `5ee7e93cdf9edaee294e88ccd39a441c78d40e1c7f2714e31d783bf6a9e5e524`.

Native screenshot checks verify the initial Home/Dashboard layouts. Destination selection, carpool fallback and failure/race cases are covered by automated tests using controlled services; this task did not create or mutate live customer bookings. Manual simulator interaction was unavailable through the desktop control bridge (`cgWindowNotFound`).

No dependency, lockfile, platform configuration, backend migration or live job assignment is changed by this task. The previously deployed handover migration must not be replayed.
