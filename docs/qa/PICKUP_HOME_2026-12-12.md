# Pickup-only carpool and focused Home — 12 December 2026

The user requested one public carpool pickup, an explicit choice of how meeting places originate, and distinct Home/Explore purposes. Existing production authorization continues for this scoped follow-up.

## Behavior

- A meeting point means the public place where passengers meet the driver for pickup. Drivers choose from the existing verified UiTM Jasin catalogue; they cannot create arbitrary public pins. The catalogue is operator-managed and remains read-only to ordinary accounts. Unused catalogue entries do not become a fourth Radar category.
- With Live Radar enabled, the selected public point is the actual booking pickup and fare origin. There is one pickup selector. Turning visibility off preserves the normal location-selection flow.
- The trip destination remains in the existing booking flow. There is no public destination selector or destination marker. The public projection never copies its name or coordinates. A generic destination label remains in the RPC only for older reader compatibility; the updated Radar UI does not render it.
- Public pickup changes update the source reference, actual pickup coordinates and recalculated fare together through the existing guarded ride-update service. Existing passenger/journey restrictions still apply. The published ride editor uses the same public catalogue; privately created rides retain their original editor.
- Home keeps stable personal actions first (My Activity, contextual Driver Hub, booking help), followed by current bookings, campus plans/invitations and saved/recent destinations. Its duplicate service grid, marketplace search/promotions and generic destination discovery are removed in the Connected Campus build.
- Explore remains the service/discovery destination. Home's Open Explore shortcut selects the existing Explore tab. The legacy non-campus hub remains available for builds where Connected Campus is disabled.

## Backend compatibility

`20261212000000_pickup_only_carpool_radar.sql` is a forward migration from the deployed Radar v2 schema. It replaces the paired-public-reference check with a pickup requirement, validates the approved pickup, makes the projection independent of a legacy destination, and reports capability version 3. It retains existing columns/references and changes no stored records, catalogue grants, RLS policies or unrelated functions. No earlier migration is replayed.

## Verification

- Full Flutter regression suite: 160 passed.
- Real PostgreSQL checks: 14 assertions passed, including pickup-only insert, public marker coordinates, private destination exclusion, legacy compatibility, full-seat removal, catalogue write denial and anonymous access denial.
- Native simulator uses actual forms, HTTP/PostgREST and PostgreSQL with ordinary QA JWT/RLS. Checks include create → map, live seats/sold refresh, public pickup changes and fare consistency, completed food aggregation, and Home/activity/Explore navigation. The existing Google map and route services are used.
- A fresh private hosted backup was restored into an isolated, TCP-disabled PostgreSQL cluster. Applying the exact candidate preserved every value in all 44 existing public tables and retained privacy grants.

All four native create-to-map/Home groups and the separate actual published-ride editor test passed. The pickup-only migration committed successfully on the hosted project, preserving every existing value across 44 public tables, unrelated functions, RLS policies and grants. Hosted post-deployment acceptance and the final normal-app visual check are recorded below after completion. No real payment, payout, email, emergency or outbound message is executed.

## Final hosted verification

The pickup-only migration deployed successfully on 12 December 2026. All 44 existing table fingerprints, unrelated functions and existing RLS/table/RPC permissions were preserved. Three hosted native acceptance tests passed with the existing QA login: actual pickup-only Create Carpool → persisted hosted row → native map marker → cancellation refresh; Marketplace regression and sold refresh; verified venue/aggregate privacy contract. The new ride has no public destination reference, its booking pickup equals the selected approved public point, and the actual destination name is absent from the carpool Radar projection. Temporary records created by this hosted run were cleaned without touching existing workflows.

Final evidence: `/private/tmp/khidma-pickup-home/{flutter-final.log,sql.log,native-final.log,edit-native.log,hosted-native.log,analyze-final.log}`. The normal `lib/main.dart` app is installed on the iPhone 17 simulator using the production backend and the existing Connected Campus build flag. App Store/Play Store publication is outside this rollout.

Final normal-app visual verification passed on iPhone 17: the Home screenshot at `/private/tmp/khidma-pickup-home/home-final.png` shows the personal task panel, contextual Driver Hub, Open Explore, booking help and saved places, without the four-service grid. The normal app remains open against the hosted backend; the test harness is closed.
