# Community tabs and transport discovery — 13 December 2026

This supersedes the Inbox tab placement in `DESTINATION_JOURNEYS_2026-12-12.md`. The user explicitly requested Community in place of Inbox for both personalities.

| Position | Normal | Driver |
| --- | --- | --- |
| 1 | Home | Dashboard |
| 2 | Transport | Jobs |
| 3 | Marketplace | Earnings |
| 4 | Community | Community |
| 5 | Profile | Profile |

Home's Community shortcut selects the existing fourth tab. Community remains shared by both personas. Inbox is a consistent message icon in Home/Dashboard, Community, Transport, Jobs and Earnings. Profile's existing Inbox entry now uses the same routing. Inbox retains campus conversations, booking chats and notifications; the rollout-disabled fallback retains notifications and booking chat access. Pushing Inbox and returning preserves the selected bottom tab. Home's unread-update badge remains on the message entry.

Transport now has a warm illustrated journey header with destination search, horizontal recent/saved solo destinations, differentiated Solo/Carpool cards, live upcoming carpool departures, journey history and a Radar shortcut. It uses the existing espresso/terracotta/cream palette and code-native vector artwork. The illustration is decorative and does not claim to show real locations.

The layout references destination-first booking and ride review in the official [Uber guide](https://www.uber.com/us/en/ride/how-it-works/) and [Grab JustGrab flow](https://www.grab.com/th/en/transport/justgrab/). No third-party artwork or branding was copied. KHIDMA keeps its actual service capabilities and fare rules.

Search retains destination matching, explicit carpool/solo choices, retry and selected-destination preservation. Existing journey recovery runs before discovery, so active trips continue to take priority. Solo and Carpool still open their dedicated booking/detail flows.

Departing soon uses the actual available-ride stream and shows at most three departures in the next 24 hours, sorted by departure. It excludes own rides, full/cancelled rides, departures within five minutes, and invalid fares. Live seat loss removes a ride. Failure displays retry rather than an empty-availability claim. Cards open the selected ride's actual detail page; no reservation is made by the preview. Recent destinations retain ownership-scoped reads, coordinate deduplication and save/remove actions.

## Verification

- Final complete Flutter suite: **220 tests passed** with the app configuration.
- Additional navigation/Inbox/return-path checks without the campus rollout flag: **6 tests passed**.
- Tests exercise ride actions, live seat changes, failure/retry, retained recent coordinates and deduplication, and enlarged text at 320 px. Community selection and Inbox push/back paths are checked in both personas.
- Static analysis completed with no errors; existing repository warnings/info remain. The new Inbox action, transport hub, journey artwork/departures and updated recent-places widget have no diagnostics.
- Final iOS simulator debug build succeeded with `lib/main.dart` as the entry point. Installed/launched on all three existing simulators without clearing sessions.
- `git diff --check` passed. No dependency, lockfile or platform configuration changes.

The native Transport page was inspected with real iOS fonts on the existing normal-mode simulator using a temporary preview entry point. This read existing data only; it created no booking, seat reservation, message or payment. The normal entry point is restored for the final simulator installation. The later compact recent-card refinement is checked with controlled large-text tests.

No dependencies, lockfiles, platform identifiers, backend migrations or live assignments are changed. Earlier handover deployment instructions are historical and must not be replayed.
