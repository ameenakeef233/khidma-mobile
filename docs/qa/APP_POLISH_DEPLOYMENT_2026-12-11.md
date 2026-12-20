# KHIDMA app polish and Radar rollout — 11 December 2026

The user's latest instruction explicitly authorizes deployment **after** the app polish and cycle verification. It supersedes the earlier production prohibition in the historical QA notes. This rollout is limited to the two current Radar migrations and verified UiTM Jasin configuration; older core/Connected Campus migrations and unrelated payment function edits must not be replayed.

## App changes

- Shared espresso/cream theme: readable secondary text, consistent typography, input focus and 48-pixel primary/secondary button targets across active screens.
- Explore: UiTM Jasin context, a focused Radar entry, direct Rides/For sale/Food spots filters, responsive service cards and secondary service sharing.
- Services opened from Home/Explore have a visible return path. Delivery tracking leads to the existing detail/actions/payment flow and explains where to resume tracking.
- Recoverable reads and stable subscriptions across activity, driver jobs, passengers, notifications, personal listings and the Home marketplace preview; profile and earnings failures have explicit recovery.
- Create/edit forms preserve drafts after connection failures. Editing a location invalidates its old selection and fare; stale route responses cannot replace a newer route. Marketplace editing can choose a delivery pickup directly.
- English UI copy across auth, driver registration, booking/history, popular destinations, listings and account actions. Existing legacy carpool RPC errors are translated in the client.
- The current hosted cancellation rule is preserved: unpaid carpool seats can be cancelled more than one hour before departure. The UI closes this action at the same cutoff. The pending `20261203000000` change to booking windows is **not** part of this rollout.
- Optional agent diagnostics require an explicit debug flag and never run in release builds.

## Verification

- 156 Flutter regression tests pass, including responsive Explore at 320/390/820 widths with enlarged text, recovery without repeated subscriptions, navigation and existing service lifecycles.
- Analyzer: zero errors; existing deprecation/unused-code diagnostics remain outside this polish.
- Native iPhone 17: all five campus tabs, the three Explore→Radar shortcuts, service return navigation, and rendering/scrolling of 26 service/support screens pass.
- Actual local HTTP/PostgREST/PostgreSQL: solo cancel/accept/start/complete; carpool join/leave/rejoin/start/complete and seat recovery pass using the restored hosted policies.
- The separate real create-to-map suite covers carpool, marketplace create/edit/sold, and completed food requests from three distinct QA users. Public markers use approved catalogue positions. Food popularity remains derived from completed requests.
- No real payment, withdrawal, SOS, email, account deletion or outbound chat is executed by acceptance.

Native evidence is under `/private/tmp/khidma-radar-real/`; ordinary Flutter logs are `/private/tmp/khidma-ui-tests-final.log` and `/private/tmp/khidma-ui-analyze-final.log`. Local QA datasets can contain completed/cancelled lifecycle records from repeat runs; older notes describing exactly one ride/listing are historical.

## Deployment gate

Fresh private logical backup restored successfully into an isolated PostgreSQL database. All **41** public tables matched the hosted backup, existing values survived the exact candidate package, and nine configuration/privacy assertions passed. File hashes, private fingerprints and a restore receipt are held with the private backup. Deployment must reject stale backup fingerprints, object collisions, changed existing data, unrelated function changes, or changed existing RLS/table/RPC grants.

Exact package:

1. `supabase/migrations/20261210000000_scoped_campus_radar.sql`
2. `supabase/migrations/20261211000000_automatic_public_radar_sources.sql`
3. `deployment/uitm-jasin/seed.sql`
4. `deployment/uitm-jasin/public_radar_places.sql`

The deployment executor strips the files' outer transaction delimiters and applies the complete package in one guarded transaction, then notifies PostgREST to reload its schema. Existing private location fields are not backfilled into the public catalogue.

## Hosted verification and final state

**Deployed successfully at 17:09 MYT on 11 December 2026.** Hosted project identity was verified before execution. The exact package above committed atomically; fingerprints show all pre-existing values across 41 public tables preserved, and unrelated functions, existing RLS policies, table grants and RPC permissions unchanged. The server now reports Radar contract version 2, three approved meeting places and two public restaurants. Postflight confirms all 17 campus tables have RLS, anonymous campus RPC execution is denied, and authenticated catalogue writes are denied.

The initial fingerprint guard stopped before DDL because Laravel and the restore connection serialized timestamps/floats differently. Comparison was corrected to use UTC and `extra_float_digits=3`, then all 41 tables matched. A fresh backup was restored and the full checks were kept. No data mismatch was waived.

**Three hosted native tests pass:** existing QA account authentication; actual Create Carpool form → hosted source row → native public map marker → cancellation removes it; actual Marketplace form → hosted row → native meetup marker → sold removes it; approved restaurant/aggregate privacy contract checks. The suite cancels only its own temporary ride and deletes only its own temporary listing. No hosted orders, payments, food completions or popularity statistics were manufactured. Hosted evidence: `/private/tmp/khidma-radar-real/hosted-native.log`.

The normal `lib/main.dart` app is installed on the simulator with the existing private build defines, using the hosted backend. Connected Campus remains build-gated (`KHIDMA_CAMPUS_ENABLED=true` in the current build). App Store/Play Store publication is not part of this simulator/backend rollout. Real financial transactions, payouts, SOS calls and email delivery are not exercised; their existing contracts remain unchanged. No unrelated pending SQL or payment Edge function change was deployed.

Final visual check: the normal production-connected app launched full-screen on iPhone 17, restored the existing QA session and rendered the Home and five-tab navigation correctly. Explore was also visually inspected as a full-screen native app; its routes and filters passed native gesture acceptance. Native Google Maps, rather than a drawn map placeholder, was used throughout create-to-marker acceptance.
