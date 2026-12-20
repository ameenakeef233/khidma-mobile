# Photos, viewed alerts and appearance — 20 December 2026

## Implemented locally

- Jobs → All includes the existing Post a carpool ride card under Available. Active and History retain their existing carpool rides.
- Radar shows listing cover photos and driver avatars as map markers, plus driver names in previews and result cards. Failed/missing images retain category icons. The embedded map opens a preview before the detail page.
- Listings support up to five photos in creation and editing, with removal, cover selection through photo order, and a swipeable detail gallery. Images selected on device are compressed to 75% quality and a maximum width of 1600 pixels. Failed saves attempt to clean up new uploads.
- Viewed non-payment alerts are stored by account, resource kind and resource ID. Acknowledgement happens after content appears in the active route and visible scroll viewport. Reopening the same pending item does not restore its badge. Payments remain counted independently until paid or otherwise no longer payable.
- Profile has a trailing sun/moon icon in its app bar for direct Light/Dark switching. Selection persists locally; System remains the initial fallback until an explicit mode is selected. Shared cards, text, controls, navigation, dialogs and Google Maps use the selected appearance; uploaded photographs remain unchanged.

## Backend migration required

`supabase/migrations/20261222000000_listing_photos_seen_attention.sql` adds the five-photo gallery column and cover synchronization, private viewed-alert history and acknowledgement RPC, and extends the existing Radar/navigation projections. It preserves the old `image_url` cover field for existing cards and clients. Prerequisites include the existing Marketplace/Radar and chat/handover attention migrations through 20261221000000.

The new migration has **not** been applied to hosted Supabase. Multiple-photo writes, driver name/avatar metadata and persistent viewed-alert behaviour require it. Existing listing cover photos now have a compatibility read through the existing Marketplace API and do not require this migration. Validate it against a disposable copy of the current schema before deployment; do not blindly push every pending migration in this dirty working tree.

## Verification

- Dart analysis completed with 0 errors, 12 warnings and 126 information notices across the existing project. This is not a clean-lint claim.
- 61 unit/widget regression cases passed across listing photos/theme/attention, Jobs navigation, Marketplace shipping, Radar/navigation, trip payment attention, service layouts, Community and Earnings.
- The standard Flutter test launcher was blocked by the sandbox's loopback socket permission. The same test suites were compiled using Flutter's frontend server and executed directly in `flutter_tester`, with VM service disabled, Flutter test assets and `test_api` setup/teardown support. Temporary runner and logs are in `/tmp/khidma-ui-updates`.
- A separate Profile integration attempt stopped on the mocked Realtime websocket response (`Unsupported operation: Mocked response`); that suite is not included in the passing count. No simulator/device or hosted acceptance run is claimed.
- SQL regression fixtures were extended in `test/sql/chat_handovers_attention.sql` and `test/sql/marketplace_shipping_and_radar.sql`. They remain unexecuted: local PostgreSQL startup was blocked at shared-memory attachment (`shmat: Operation not permitted`).
- `git diff --check` passed. No commit, push or hosted deployment was performed.

## Remaining release work

Run the SQL fixtures against an isolated database with the new migration, apply the reviewed migration to the intended Supabase environment, rebuild/hot-restart the Flutter app, then verify actual multi-photo uploads and rendered Google Maps markers on a device. Existing unrelated local changes were retained.

## Requested iPhone update attempt — 20 December, 09:45 MYT

The user requested installation on the existing paired iPhone. A signed release build numbered 23 was attempted with the existing ignored `dart_defines.json`. No app installation or launch was completed.

- CoreDevice discovery failed to initialize its XPC service and timed out.
- Xcode package resolution was blocked from writing SwiftPM diagnostic/cache files outside the permitted workspace. Redirecting compiler module caches into `/tmp` did not resolve the remaining SwiftPM cache restriction.
- The existing database read helper could not resolve the configured database hostname. No migration or hosted write occurred.
- Existing source/configuration and app data were not cleared. Build logs are `/tmp/khidma-ui-updates/iphone-build23.log` and `iphone-build23-cached.log`.

The next installation must be run from a normal authorized Mac terminal or a session with Xcode/CoreDevice access; the Supabase migration remains pending.

## Follow-up: Profile text, large photo previews and existing Radar photos

- Profile identity text and menu labels use the active palette explicitly. Public-profile header text and gradient also follow Light/Dark. Tests cover both themes with a white inherited text style.
- Listing creation/editing uses a full-width, 240-pixel-high photo area. Existing and newly selected photos can be swiped at full size, removed individually and supplemented up to the five-photo cap.
- Radar fills missing cover URLs by reading only `id,image_url` for the available listing IDs already returned as pins. This uses the existing Marketplace RLS policies, performs one batched lookup, skips the lookup when the RPC already supplies covers and retains pins if a photo lookup fails. Existing listings do not need to be recreated for their covers to appear.
- All 57 selected unit/widget tests passed after these fixes; analysis completed with no errors. Device installation and hosted deployment were not performed by this follow-up. The user must rebuild/install to see these latest fixes on the phone while CoreDevice remains unavailable to this session.

## Follow-up: Profile menu surfaces and icon-only theme control

The user identified the remaining white backgrounds specifically in the menu groups, while identity, mode and account-action cards already displayed correctly. `CampusGroup` now sets both its Material surface and its tile backgrounds, title colours and subtitle colours explicitly from the active palette. This prevents inherited white tile colours from overriding dark menu surfaces.

The Settings/Appearance card has been removed. A single sun/moon `ThemeToggleButton` is the last action at the right of Profile's app bar. One tap selects and persists the opposite Light/Dark mode, with a brief in-flight guard while preferences are saved.

Validation now includes actual REST-fixture-backed `ProfilePage` rendering, real app-bar icon placement and both-direction theme switching on standard and 320-pixel-wide layouts. A deliberately offline injected Realtime transport keeps these UI tests independent of sockets. All **61** functional unit/widget cases pass, with setup/teardown excluded from the count. Analysis has **0 errors**, with the existing warning/style diagnostics still present. The latest changes have not been installed on the iPhone by this session.
