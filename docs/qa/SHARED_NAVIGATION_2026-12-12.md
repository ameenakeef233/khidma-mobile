> **Latest navigation — 12 December 2026:** the user replaced the shared Market/Community tabs with Home / Transport / Marketplace and Dashboard / Jobs / Earnings. Destination search, separate Solo/Carpool journeys, Home Radar and marketplace cards are documented in [the current journey report](DESTINATION_JOURNEYS_2026-12-12.md). Earlier navigation instructions below are historical. Do not replay deployed migrations.

# Shared navigation — 12 December 2026

Implemented the agreed five destinations for both personalities:

| Position | Normal | Driver |
| --- | --- | --- |
| 1 | Home | Work |
| 2 | Market | Market |
| 3 | Community | Community |
| 4 | Inbox | Inbox |
| 5 | Profile | Profile |

`MainTab` separates bottom-tab positions from Home's existing service shortcut IDs. Marketplace shortcuts now select Market; Ride, Carpool and Delivery open their service pages; Profile and Community select their shared destinations. The Campus rollout flag retains its backend gating while keeping navigation positions stable.

Home contains a discovery section with Live Radar, a Community shortcut and a full Explore detail page with a visible return button. Marketplace promotions remain on Home. Community social flows are available in both personalities; existing booking and driver-job action guards continue to apply to shared service resources.

Work directly shows Available / Active / History with Solo, Carpool and Delivery service filters. Accepted jobs switch to Active. History retains completed/cancelled records; purchased and awaiting-approval deliveries stay Active. Carpool posting is in Available, owned upcoming/in-progress rides in Active, and past rides in History. Availability, earnings, Market and handover remain accessible. Market has a shared purchase-history action for both modes.

Work keeps an assignment-aware location broadcaster alive across the other bottom tabs. Its enabled state can change without remounting the workspace or resetting its selected service. Tracking stops when there are no active assigned jobs. UI surfaces, controls and route markers use the existing KHIDMA palette.

## Verification

- Full Flutter suite with Connected Campus enabled: **198 tests passed**.
- Additional default-flag navigation/community checks: **5 tests passed**.
- Tests cover destination order and selection, Community in both modes, Market purchase history, Inbox/Profile/handover routes, Explore return, Home discovery at large text sizes, job ownership/stage filtering, Solo/Delivery acceptance, Carpool posting/history and narrow-screen Work layout.
- Static analysis: no errors; existing repository warning/info diagnostics remain.
- iOS simulator debug build succeeded. Updated all three existing QA simulators without clearing sessions. Inspected screenshots of Home and Work: Market second, Community third, consistent espresso/cream/terracotta styling.

No backend migration, dependency, lockfile, platform identifier or live job assignment was changed for this navigation task. The previously deployed handover migration was not replayed.
