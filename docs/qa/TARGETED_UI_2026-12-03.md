# Targeted UI refinement — 2026-12-03

Scope: pricing alignment, hidden empty Home sections, admin UUID presentation, and carpool discovery/history. This follows mobile `5ea9aa1` and admin `999e746`; no backend deployment, migration, payment, or unrelated record change.

## Implementation

- `AdaptiveAmountRow` now uses a stable two-column row. Delivery receipt and flow summaries, solo fare cards, and Home cards inherit aligned trailing amounts; `CarpoolFareCard` uses the same component with a full-width divider and emphasized total. Amount calculations are unchanged.
- `HomeActiveDashboard` independently hides each loaded-empty section, including its heading and padding. It keeps a loading/error surface and watches parent carpool rides so an expired passenger booking does not leave an empty section. Existing ownership, lifecycle actions, and realtime streams remain.
- Carpool discovery retains eligible public rides and Post Ride. Own ride management and history are removed from discovery. Posting a tagged ride now opens its existing detail page; active owned rides remain on Home. My Activity Carpool merges driver-owned rides and passenger bookings, labels their roles, and classifies a passenger booking using its parent ride's terminal or expired state.
- Admin UUID presentation is recorded separately in the admin repository QA note and committed locally at `15aaccc`. No database identifier or route changed.

## Direct runtime evidence

- Both original `./run_driver.sh` and `./run_user.sh` launched the current source on iPhone 17 and iPhone 17 Pro. Driver Home with no records showed neither heading nor gap. Driver Carpool showed only Available rides and Post Ride; his own newly posted ride was absent from public discovery.
- On iPhone 17, driver1 posted ride `ab444c8d-e8d4-4c48-b367-183b0471b7f7`, tagged `QA targeted UI refinement 2026-12-03`, route from current Segamat GPS to UiTM Segamat, fare RM 9.07 per seat / RM 27.21 trip total. The fare rows shared a trailing edge and the divider spanned the card. Posting opened Ride details with 0/3 seats, Start Trip, Cancel ride, and Edit ride. Home showed it under Your Active Jobs with no customer section. Starting then completing through Home updated the job and removed the section automatically; My Activity > Carpool > Past retained the completed driver ride. A read-only hosted query confirmed `completed` and the same tag. No passenger joined and payment state was untouched.
- On iPhone 17 Pro, customer Home had no active section, Carpool discovery showed no unavailable rides, and My Activity > Carpool > Past displayed the previously misclassified cancelled passenger booking. Before the parent-ride correction, that same accepted booking had appeared under Ongoing. No new passenger booking was made.
- No new RenderFlex or location suggestion exception appeared in the inspected runtime screens. No source-controlled before/after screenshot artifact was produced in this run; the fare card and both activity states were inspected directly in Simulator.

## Final automated evidence

- Flutter: **112 passed** (`/private/tmp/khidma-ui-final-flutter.log`). Targeted carpool and Home regressions also passed; the final Home test verifies parent-ride loading and terminal removal.
- Analyzer: **zero errors**, 22 warnings and 57 informational diagnostics (`/private/tmp/khidma-ui-final-analyze.log`); exit 1 is from non-error diagnostics.
- Current-source iOS simulator build: **passed** (`/private/tmp/khidma-ui-final-build.log`).
- Laravel: **53 tests, 434 assertions passed** (`/private/tmp/khidma-ui-final-admin.log`).

## Limits

The real admin browser session expired on reload, and the user restored the login. In the authenticated browser, a Transport Booking detail showed shortened ID, rider ID, and driver ID; the full values were inspectable in the accessible label/tooltip. Copy ID placed the complete 36-character UUID on the clipboard, verified by pasting into the address field without navigation. The original record URL still used the full UUID. Home combinations involving a driver acting as a customer, both sections populated, and cancellation-driven last-card removal are supported by scoped widget tests and prior runtime evidence but were not all repeated as hosted QA mutations. The completed QA ride had no passenger. Existing unrelated records were preserved.
