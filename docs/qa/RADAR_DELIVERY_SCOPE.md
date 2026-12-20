> **Latest status — 12 December 2026:** pickup-only carpool (Radar v3) and distinct Home/Explore behavior supersede the earlier paired-public-destination flow. See [current pickup/Home report](PICKUP_HOME_2026-12-12.md). The forward migration is deployed and existing data/policies were preserved.

# Automatic public Live Radar — current implementation

**Latest authorization:** the user approved production deployment on 11 December 2026 after whole-app polish and cycle verification. See [current rollout report](APP_POLISH_DEPLOYMENT_2026-12-11.md). Earlier prohibitions below are historical.

Production Radar v2, scoped delivery and the verified UiTM Jasin configuration were deployed on 11 December 2026 after approval, backup restoration and native verification. All pre-existing values across 41 tables and unrelated functions/RLS/grants were preserved. The local `LOCAL DB` build remains a reproducible acceptance environment; the current rollout and hosted verification are recorded in the linked report.

## Creation and automatic discovery

Create Carpool and Add Listing now include `Show on Live Radar`, enabled by default when Connected Campus is enabled. The user selects verified public meeting places within the original creation form. Carpool saves its public pickup and destination IDs in the original ride INSERT; Marketplace saves its public meetup ID in the original listing INSERT. There is no second publish-pin call or manual post-creation publication step.

The Radar RPC joins those source IDs to `campus_radar_places`, an operator-managed, authenticated read-only catalogue. It obtains displayed names and coordinates from that catalogue, never from private booking pickup/destination coordinates, free-text listing location, private driver position, orders or activity history. Old arbitrary/manual pins cannot bypass this projection. Existing owners can manage the public choices using the existing meeting-point icon, now backed by the same approved-place fields. No private addresses are retrospectively published.

Turning map visibility off keeps the existing private creation path. Older source records have no public-place references and stay off Radar until their owner selects approved places. A missing/unmigrated backend now produces an explicit setup message rather than a misleading empty map. Publication rejects partial public routes and departures less than five minutes ahead. The existing open-status, available-seat and five-minute joining rules remain authoritative; full/cancelled rides and sold listings disappear on refresh.

Food spots are calculated automatically from real completed food requests linked to an approved public restaurant. Both the restaurant and each displayed food item require at least three distinct requesters. Counts represent completed requests containing an item; repeated names within one request are deduplicated. Instructions, destination, individual order IDs, participants, receipts and personal activity times are absent from the projection. Legacy free-text instructions are not mined. The food-only empty state explains the threshold.

The existing shared authenticated watcher refreshes on source events and uses its 15-second authoritative polling fallback when realtime is unavailable. New ride/delivery detail reads reuse that watcher to avoid treating a missing realtime transport as a missing saved record. Existing booking, payment, shopping approval and navigation flows are preserved.

## Campus and public venues

UiTM Jasin is the selected campus. `deployment/uitm-jasin/verified_locations.json` retains the mapped polygon and public restaurant verification. See [boundary and venue evidence](../../deployment/uitm-jasin/BOUNDARY_EVIDENCE.md) for UiTM/OpenStreetMap/Google sources and the distinction between an operational mapped geofence and a cadastral survey.

`seed.sql` supplies the campus polygon and two verified food venues. `public_radar_places.sql` supplies those restaurants plus the independently verified public UiTM Jasin entrance for ride/listing meeting points. Pickup scope validation still checks the polygon on both client and server. Changing scope clears pickup and route; editing location text invalidates the route. Missing configuration disables scoped pickup selection with a clear message and Retry.

## Real backend verification — 11 December 2026

- **151 Flutter tests passed**, including atomic source/public-ID insertion, ownership restrictions, legacy-backend setup recovery, route/scope validation and existing regressions.
- **112 SQL assertions passed** in a separate disposable database, covering the existing campus/privacy suite plus automatic publication, inactive/unapproved place rejection, private/manual-pin exclusion and live source changes.
- **Three native iPhone 17 end-to-end flows passed against real HTTP and PostgreSQL**, with Flutter's HTTP mock override disabled. Actual forms created persisted records with server-generated UUIDs; the native map received the corresponding real Radar projection. Carpool seat changes/full removal and Marketplace sold removal refreshed automatically without injected invalidation events. The actual food booking form and existing runner acceptance/purchase/start/complete services produced three completed requests by three distinct QA users; the aggregate increased by exactly three.
- **Nine real HTTP security checks passed**: source persistence, other-owner update rejection, catalogue write rejection, anonymous discovery rejection, forged JWT rejection, private booking pickup retention, private text exclusion, public marker coordinates, and no individual order ID in food statistics.
- Full analysis: **zero errors**, 102 pre-existing warning/info diagnostics elsewhere. No diagnostics in the new publication service/fields or real backend test files.
- iOS simulator build/run passed. Current native logs are `/private/tmp/khidma-radar-real/native.log`; structured persisted-source/RPC evidence is `/private/tmp/khidma-radar-real/evidence.json`.

The real backend began with zero rides, listings and delivery requests. After acceptance, only duplicate records from retries in this task's dedicated database were removed. The final retained dataset is one actual created ride, one actual created listing and three completed delivery requests from three distinct requesters. A real authenticated Radar RPC returns exactly the three requested categories. A further owner-authorized REST edit moved the listing meetup to the other approved restaurant; its marker followed the new public reference. The retained three categories therefore occupy three distinct verified public locations. No map rows or popularity counts are generated in memory.

This environment uses a schema-only copy of the inspected public backup, restored RLS, ordinary authenticated local JWTs, PostgreSQL 17.11, and official digest-verified PostgREST 16.8. PostgreSQL TCP is disabled; both HTTP services bind only to loopback. Only read-only location/route requests may reach existing hosted map functions. The gateway cannot send hosted booking/payment/email/account-deletion mutations. Receipt files and QA identities are test fixtures; no real goods or funds moved.

No hosted GoTrue/Auth, Storage or native Supabase Realtime acceptance is claimed. The real 15-second polling fallback was exercised; realtime events were not faked. [Real backend setup and commands](../../test/real_backend/README.md) explain reproduction and current local endpoints.

## Approved deployment — 11 December 2026

Review the actual target before any later deployment. Do not run blanket `db push` or replay already deployed core migrations. The local candidate package is:

1. Existing Connected Campus schema (`20261207000000`) — already deployed historically; prerequisite only, do not replay.
2. `20261210000000_scoped_campus_radar.sql` — scoped delivery fields, food/public data protection and polygon configuration.
3. `20261211000000_automatic_public_radar_sources.sql` — approved meeting-place catalogue, source references, validation and versioned automatic Radar projection.
4. `deployment/uitm-jasin/seed.sql`, then `public_radar_places.sql` — reviewed public configuration only.

The two current candidate migrations and both UiTM Jasin seed files were deployed as one guarded transaction after the latest explicit approval. The prerequisite was not replayed. No blanket db push, unrelated payment deployment, dependency change, commit or push was performed. App source updates require an app build with KHIDMA_CAMPUS_ENABLED=true. See the current rollout report for final hosted test status.
