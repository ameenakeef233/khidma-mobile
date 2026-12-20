# KHIDMA mobile handover — 8 December 2026

## Completed
- Booking chat inbox tiles have a local Material surface so the decorated card
  no longer obscures ListTile ink effects.
- Home keeps listening through retryable auth refresh errors. The inbox shows
  a retry action and handles repeated failed requests without an uncaught error.

## Verified locally
- 12 tests passed across chat_refresh_test.dart, transport_chat_test.dart
  and auth_service_test.dart using flutter test --no-pub.
- Flutter widget runtime rendered and pressed a transport conversation after
  two simulated failures and recovery, without a rendering assertion.
- The Home auth stream delivered token refresh and sign-out after two
  simulated retryable errors. No live session or simulator was used.

## Remaining
No outstanding work for these two local fixes. Live network recovery was
not exercised. Connected Campus was already deployed and was left unchanged.
No admin edits, hosted changes, commits or pushes.

## Connected Campus hosted acceptance — 8 December 2026
- Reused the existing QA Campus 2026-12-08 Circle. Prior hosted evidence
  (/private/tmp/khidma-campus-hosted-qa.log) confirms both named invitees
  accepted, wrong accounts were rejected and removed membership lost access.
  iPhone 17 showed the owner, members, Circle messages and shared plan.
- Driver 1 shared one existing completed solo booking status with User 1 via
  the hosted in-app share_private action. The recipient thread returned one
  matching card with only title, detail, scope and status. User 2 had no
  matching card or preview. Forwarding to User 2 and the Circle was rejected.
- User 1 on iPhone 17 Pro Max opened Inbox → driver1 (2 unread), saw the
  plan and status, opened Shared trip status and returned to zero unread.
  The share was initiated via RPC, not the sender form. No external sharing.
- iPhone 17 Pro showed QA Library meeting point under Radar → Plans and
  the linked QA Campus Library details. Prior hosted checks covered member
  visibility and removal. No invitation or Radar mutations were replayed.
- Rebuilt only for the Pro because the old binary predated the chat fixes.
  Inbox → Booking conversations listed Marketplace, carpool and transport.
  Confirmed English “No messages yet”, existing transport history and composer.
  No new booking message sent. No functional blocker in the five checks.

## Credential exposure audit — 8 December 2026

Paths below are relative to ~/Developer/fyptest (mobile) or ~/Developer/admin.
A local automated scan checked provider patterns, credential assignments,
opaque literals, encoded defines and exact local secret matches. Gitleaks,
TruffleHog, detect-secrets and git-secrets were unavailable. Scanned HEAD,
index, working files including nonignored untracked files, all local Git
objects including commit messages, reflogs, stash and unreachable blobs.
Mobile had 344 indexed files, 369 working files, 243 reachable commits,
three local and three remote-tracking branches. Admin had 165 indexed files,
168 working files, five reachable commits, two local and one remote-tracking
branch. Neither repo had tags or staged changes. No fetch or live credential
tests. Remote-only refs, provider restrictions, distributed builds and
external logs remain unverified. Pattern scans cannot rule out every secret.

### Findings and actions
- High — Mobile lib/pages/loginpage.dart contained a hardcoded password
  matching the ignored Driver 1 and User 1 configuration. Found in changes
  a3cabe318, 409ca6f3b and ee6ee660c, local main and
  feature/app-overlay-booking-delivery tips, all three origin branch tips
  and stash. Current local audit branch source is clean. Reset the affected
  QA passwords separately, use unique passwords, invalidate old sessions
  and carry the clean login implementation to affected branches before use.
  Review the other two QA accounts for password reuse. A numeric test price
  match in test/campus_experience_test.dart is unrelated to authentication.
- High — Mobile dart_defines.json passed Places and Geocoding server keys
  into Flutter. Encoded copies were confirmed in ios/Flutter/Generated.xcconfig
  and ios/Flutter/flutter_export_environment.sh. Moved both settings intact
  into ignored .env.google-location.local, outside build inputs. Regenerated
  iOS configuration without defines and verified zero password/API key defines.
  No server key match in the sampled simulator kernel or Info.plist. Review
  earlier artifacts, CI logs and Google usage, restrict server keys and replace
  any exposed keys separately. Keep server values in Edge Function secrets.
  lib/services/quick_login_config.dart now requires debug mode and explicit
  opt-in. Never distribute QA builds or pass QA defines to release jobs.
- High at exposure, revoked — Admin config/services.php in c2787ef51, both
  local tips, origin/codex/khidma-quality-audit, HEAD and index still contain
  the known Resend key. Preserved the existing unstaged environment-only fix.
  Cleared only the matching revoked value in ignored admin .env. Supply a
  valid server-only RESEND_API_KEY separately if email is required. Preserve
  the source fix when integrating changes. No history cleanup performed.
- Medium — Mobile supabase/functions/toyyibpay-callback/index.ts logged
  the complete callback including its authentication hash before validation.
  Removed the raw log locally. Review existing function logs and retention.
  Hosted code is unchanged. No literal ToyyibPay merchant secret was found.
- Medium — Admin .gitignore now excludes .env.* except .env.example, which
  documents an empty Resend setting. Verified ignore rules in both repos.
  Restricted local admin .env, mobile dart_defines.json, .env.google-location.local
  and ios/Flutter/GoogleMaps.xcconfig to owner access. Keep admin debug off
  outside local development.
- Public client configuration — Mobile lib/main.dart contains a Supabase
  publishable key. Keep RLS enforced. ios/Runner/Info.plist references the
  ignored Google Maps SDK setting. Two other Google key strings appeared
  only in unreachable local iOS plist, Swift and configuration blobs
  (005d6f3fc, 33739910f, 4af7e91ca). Original paths were not recoverable.
  Verify iOS bundle and Maps SDK API restrictions and retire unused keys.
- No confirmed current working-source literals for Gemini, Supabase service
  role, Laravel APP_KEY or database credentials. Admin config/app.php and
  config/database.php use environment settings. Mobile supabase/functions/
  smart-match, create-payment, toyyibpay-callback, google-location,
  compute-route and send-notification-email read server keys at runtime.

Targeted Flutter tests passed for default login, debug opt-in and the
ToyyibPay callback contract. PHP syntax, ignore checks and scoped diff
checks passed. No credential rotation, history rewrite, commit, push or
deployment. Remaining work is owner/provider follow-up above.

## Final regression — 8 December 2026
- One run each. Flutter 132 passed. Analyzer 0 errors, 21 warnings and
  91 info diagnostics (nonzero exit). Laravel 57 passed, 455 assertions.
  Debug iOS simulator build passed. No blocking failures or retests.
- Fresh isolated local Connected Campus database passed 63 SQL checks
  (lifecycle, private sharing and permissions) and five six-client scenarios
  (joins, message retries, responses, invitations, unread state and removal).
  No legacy standalone SQL suites, release signing or physical-device run.
  Hosted journeys above were not repeated. The callback logging change has
  local contract coverage only. No deployment or live payment test.
- Only this handover changed during verification. Both repos are on
  codex/khidma-quality-audit, nothing staged, git diff --check clean.
  Mobile 18 modified and 25 untracked. Admin 7 modified and 3 untracked.
  Local regression is green apart from analyzer diagnostics. Review staging,
  include the admin Resend removal and exclude local device scripts before
  committing. Hold push for credential follow-up and branch review above.
  No commit, push, deployment or rotation.

### Pending file inventory (M modified, ?? untracked)

fyptest
~~~
 M docs/qa/CURRENT_TASK.md
 M docs/qa/DEPLOYMENT_PACKAGE.md
 M docs/qa/HANDOVER.md
 M lib/navigation/main_navigation.dart
 M lib/pages/booking_detail_page.dart
 M lib/pages/carpool_ride_detail_page.dart
 M lib/pages/chat_inbox_page.dart
 M lib/pages/delivery_detail_page.dart
 M lib/pages/homepage.dart
 M lib/pages/listing_detail_page.dart
 M lib/pages/profilepage.dart
 M lib/pages/transportpage.dart
 M lib/services/auth_service.dart
 M lib/services/quick_login_config.dart
 M lib/widgets/app_banner_host.dart
 M supabase/functions/toyyibpay-callback/index.ts
 M test/toyyibpay_callback_contract_test.dart
 M test/widget_test.dart
?? HANDOVER.md
?? deployment/connected-campus/verify.sql
?? docs/qa/CONNECTED_CAMPUS.md
?? docs/qa/CONNECTED_CAMPUS_DEPLOYMENT.md
?? lib/models/shared_resource.dart
?? lib/pages/campus_inbox_page.dart
?? lib/pages/campus_private_share_page.dart
?? lib/pages/campus_radar_page.dart
?? lib/pages/campus_resource_page.dart
?? lib/pages/community_page.dart
?? lib/pages/explore_page.dart
?? lib/services/campus_service.dart
?? lib/widgets/campus_home_context.dart
?? lib/widgets/campus_recent_places.dart
?? lib/widgets/campus_sharing.dart
?? lib/widgets/campus_ui.dart
?? run_iphone.sh
?? supabase/migrations/20261207000000_connected_campus.sql
?? test/campus_experience_test.dart
?? test/chat_refresh_test.dart
?? test/sql/connected_campus.sql
?? test/sql/connected_campus_concurrency.py
?? test/sql/connected_campus_lifecycle.sql
?? test/sql/connected_campus_permissions.sql
?? test/sql/connected_campus_private.sql
~~~

admin
~~~
 M .env.example
 M .gitignore
 M app/Http/Controllers/Admin/UserController.php
 M config/services.php
 M resources/views/admin/users/show.blade.php
 M resources/views/layouts/admin.blade.php
 M routes/web.php
?? app/Http/Controllers/Admin/CommunityReportController.php
?? resources/views/admin/community-reports.blade.php
?? tests/Feature/Admin/CommunityIntegrationTest.php
~~~

## Security remediation checklist — release gates

Paths use M = /Users/macbook/Developer/fyptest and A = /Users/macbook/Developer/admin.
Local fixes below are on codex/khidma-quality-audit. Branch names reflect
local and origin-tracking refs at audit time. Ignored files are machine-local.

### QA sign-in
- [ ] Reset driver1@khidma.com and user1@khidma.com to different unique
  passwords and revoke existing sessions. Check user2@khidma.com and
  user3@khidma.com for reuse and reset if reused. Only the first two matched.
- [ ] Carry clean M/lib/pages/loginpage.dart to main,
  feature/app-overlay-booking-delivery, origin/main,
  origin/feature/app-overlay-booking-delivery and origin/codex/khidma-quality-audit
  through their source branches. Do not restore the affected stash unchanged.
  Ship M/lib/services/quick_login_config.dart debug opt-in guard. Exclude
  M/dart_defines.json and QA credentials from release builds and CI logs.

### Google Cloud → APIs & Services → Credentials
Identifiers are the first 16 hexadecimal characters of SHA-256 of each
key value, not Cloud resource IDs. Match privately before changing keys.
- [ ] Treat both server keys copied to M/dart_defines.json,
  M/ios/Flutter/Generated.xcconfig and M/ios/Flutter/flutter_export_environment.sh
  as exposed build inputs. No Git branch exposure confirmed. Keep them out
  of Flutter. Replace both in Supabase Edge Function Secrets, verify service
  responses, then revoke old keys. Review prior builds, CI logs and API usage.
  Ignored M/.env.google-location.local is local storage only.
  - GOOGLE_PLACES_API_KEY `d2add280a48ca15e` → Places API (New) only.
  - GOOGLE_GEOCODING_API_KEY `dc6e86bf50a2a6ed` → Geocoding API only.
  - For both, restrict to verified static server egress IPs. If unavailable,
    arrange fixed egress first. Do not allowlist a guessed IP or the phone.
    M/supabase/functions/google-location/index.ts reads both at runtime.
- [ ] Keep GOOGLE_MAPS_API_KEY `0a5f67fe8a9e9970` in ignored
  M/ios/Flutter/GoogleMaps.xcconfig. Restrict to iOS app com.akiff.Khidma
  and Maps SDK for iOS only. M/ios/Runner/Info.plist supplies it to
  M/ios/Runner/AppDelegate.swift. Normal client inclusion alone needs no rotation.
- [ ] Review historical iOS keys `b1da36678db76d6e` (005d6f3fc, 33739910f)
  and `f417c3c8d583a8b5` (4af7e91ca). Unreachable mobile blobs only, no
  recoverable paths or branches. Retire unused keys. If still used for this
  app, apply the same iOS restrictions and replace any compromised key.
- [x] Two offline Flutter checks passed without either server define.
  M/lib/services/places_service.dart returned autocomplete, place details
  and reverse geocoding via mocked google-location. M/lib/services/routes_service.dart
  returned a polyline via mocked compute-route, which uses separate ROUTES_API_KEY
  in M/supabase/functions/compute-route/index.ts (Routes API only, no leak found).
  Autocomplete rendered. Built simulator plist matched the iOS key and bundle.
- [ ] Before release, check live tiles, search, pin address and routing after
  restrictions or rotation. Offline checks cannot verify provider authorization.

### Resend and admin
- [ ] Old key already revoked. Ship the environment-only A/config/services.php
  fix to main, codex/khidma-quality-audit and origin/codex/khidma-quality-audit
  (affected commit c2787ef51). Include A/.gitignore and blank A/.env.example.
  Set APP_DEBUG=false outside development and refresh Laravel config cache.
- [ ] If email is enabled, issue fresh sending-only keys scoped to the sending
  domain, preferably separate per consumer. Set RESEND_API_KEY in A/.env
  locally and in the deployed Laravel service's secret environment in production.
  For M/supabase/functions/send-notification-email/index.ts use Supabase project
  hxrhegbxpigijevoxydj → Edge Functions → Secrets → RESEND_API_KEY.
  No evidence the function used the revoked value. Never put keys in Flutter.

### ToyyibPay and deployment
- [ ] **Yes, deploy toyyibpay-callback before release.** The raw payload/hash
  log removal in M/supabase/functions/toyyibpay-callback/index.ts is local
  only on codex/khidma-quality-audit. Verify deployed logs omit payloads and
  hashes, restrict access to old logs and review retention. No merchant secret
  exposure confirmed, so no automatic merchant-key rotation.
- [ ] Release the mobile and admin fixes above. Keep RLS enforced for the
  publishable key in M/lib/main.dart. No rotation indicated for that key.
  No Connected Campus redeployment. No further function code deployment
  identified for secret-only updates.

[Google restrictions](https://developers.google.com/maps/api-security-best-practices) ·
[Supabase function secrets](https://supabase.com/docs/guides/functions/secrets)

## Final verification after remediation planning — 8 December 2026

- One run each. Flutter 132/132 passed. Laravel 57/57 passed (455 assertions).
  Isolated local Connected Campus SQL passed 63 checks. Debug iOS simulator
  build succeeded. Flutter analyzer exited 1 with 0 errors, 21 warnings and
  91 info diagnostics. No new blocking failures or code fixes.
- Only HANDOVER.md edited this pass. Inventory above remains current, mobile
  18 modified and 25 untracked, admin 7 modified and 3 untracked, none staged.
- Ready for selective local commit after reviewing the inventory. Include
  security fixes and exclude local device scripts. Hold push and release
  pending the security checklist above. No credentials changed or fixes
  deployed. No hosted, audit or concurrency checks repeated.
