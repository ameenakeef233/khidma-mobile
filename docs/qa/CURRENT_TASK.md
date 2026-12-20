> **Latest chat update — 19 December 2026:** One chat per person, service context on messages, no Follow requirement for chatting, and mutual Follow for group invitations. See [the person-chat report](PERSON_CHAT_CONTEXTS_2026-12-19.md). Earlier chat rules and deployment holds below are historical.

## Latest refresh follow-up — 2026-12-14

Build 15 installed, version verified and launched on the iPhone. Pull-to-refresh added to the appropriate data pages with empty/error recovery, awaited responses and preserved search/filter state. Evidence: [PULL_TO_REFRESH_2026-12-14.md](PULL_TO_REFRESH_2026-12-14.md). Forms, chat composers and live maps keep their existing gestures. No backend deployment or dependency change.

## Latest UI follow-up — 2026-12-14

Build 14 installed and launched on the iPhone. Centered menu titles, removed redundant persona/intro cards, flattened listing details, consolidated own Profile and added authenticated name/email editing. Verified email synchronization migration deployed after isolated restore checks. Evidence: [UI_SIMPLIFICATION_2026-12-14.md](UI_SIMPLIFICATION_2026-12-14.md). This supersedes the build 13 profile layout; older entries below are historical.

> **Latest navigation — 13 December 2026:** Community replaces Inbox in the fourth tab for both personas. Inbox moves to message actions, and Transport has a new discovery layout. See [the current Community/Transport report](COMMUNITY_TRANSPORT_2026-12-13.md). Earlier tab placements below are historical.

> **Latest navigation — 12 December 2026:** the user replaced the shared Market/Community tabs with Home / Transport / Marketplace and Dashboard / Jobs / Earnings. Destination search, separate Solo/Carpool journeys, Home Radar and marketplace cards are documented in [the current journey report](DESTINATION_JOURNEYS_2026-12-12.md). Earlier navigation instructions below are historical. Do not replay deployed migrations.

> **Latest status — 12 December 2026:** pickup-only carpool (Radar v3) and distinct Home/Explore behavior supersede the earlier paired-public-destination flow. See [current pickup/Home report](PICKUP_HOME_2026-12-12.md). The forward migration is deployed and existing data/policies were preserved.

> **Latest status — 11 December 2026:** user-approved app polish and Radar/scoped-delivery rollout are documented in [the current report](APP_POLISH_DEPLOYMENT_2026-12-11.md). Production Radar v2 and the UiTM Jasin catalogue are deployed; existing data and policies were preserved. Three hosted native acceptance tests also passed and their temporary QA records were cleaned. Earlier deployment holds and next-action instructions in this file are historical and must not be replayed.

## Approved deployment executed — 2026-12-08

Exactly `20261207000000_connected_campus.sql` (approved SHA-256 unchanged) deployed to `hxrhegbxpigijevoxydj`. Fresh private backup `/private/tmp/khidma-campus-backup-20261208022654/public.dump`; successful isolated restore in `khidma_07b_disposable_campus_restore9`, all 27 public counts matched, candidate migration passed against restored actual schema. Initial restore into restore8 stopped on an already-existing empty public schema; no hosted changes occurred until a fresh successful restore. Portable restore preserved policies/grants and used local auth-ID stubs; Auth/Storage are outside the public backup scope. Deployment verified all existing table data digests, public function definitions and RLS policies unchanged. No other migrations, Edge Functions or commits executed.

Next: hosted catalog verification, actual three-simulator campus journeys, security/history audit (never output secrets), analyzer triage and final regression. Do not replay migration. Latest user prohibits commits, pushes, credential rotation, destructive operations and history rewriting without further approval.

# Current checkpoint — 2026-12-08

Connected Campus is awaiting explicit deployment approval. Read `CONNECTED_CAMPUS_DEPLOYMENT.md` and the latest section of `CONNECTED_CAMPUS.md`. Preserve all uncommitted work in both repositories. Latest user prohibits commits, pushes, history rewrites, credential rotation and destructive operations without separate approval. Exactly one campus migration is proposed; no Edge Functions or prior pending carpool migration. Fresh tested backup is a mandatory pre-deployment gate. After approval: hosted verification on original three simulators, complete regression, secret-safe source/config/branches/history audit, fix verified issues, report actual evidence. No external sharing or website work.

## Latest scope revision — Connected Campus, in-app sharing only

Resume from `CONNECTED_CAMPUS.md`. External sharing/website/deep links were explicitly removed from this task; they are not blockers. Preserve implemented UX/Circles/Radar and user-owned `run_iphone.sh`. New campus migration remains undeployed. Revised mobile targeted tests: 13 passing; final SQL, graphical and full regression checks pending. Prepare one exact deployment package and request approval before any hosted changes.

# Active task — Connected Campus (2026-12-07)

This supersedes older stopping points below. Continue the four requested connected campus enhancements; do not restart historical audits. See `CONNECTED_CAMPUS.md` for current implementation and exact next steps. Uncommitted changes are this task's work; preserve user-owned `run_iphone.sh`. No campus hosted migration or deployment is authorized. Baseline mobile `c0356e2`, admin `15aaccc`; Flutter baseline 117 passing. Local database suite now 45 checks plus six-client concurrency passing. Current iOS build is in progress, not yet claimed passed.

# Current continuation checkpoint — 2026-11-29

## Authentication task — 2026-12-04

Scoped mode switch, normal registration/login, four configured Quick Login choices, two new QA accounts, three-device runtime checks and local commit are complete. Evidence: `AUTH_MODES_2026-12-04.md`. Ignored test credentials were not staged. No broader audit or hosted backend deployment is part of this task. Stop this scope.

## Carpool policy task — 2026-12-03

Local implementation, tests and commit are complete. See `CARPOOL_POLICY_2026-12-03.md` for exact code, isolated database evidence, deployment order, recovery and runtime limits. The incremental migration is **pending separate hosted approval**. Do not deploy it or the staged payment function under current authorization. Stop this scoped task; hosted policy verification remains the exact future action after approval.

## Targeted UI task — 2026-12-03

Implementation, simulator checks, authenticated Laravel UUID/copy check, and read-only hosted QA ride verification are complete as recorded in `TARGETED_UI_2026-12-03.md`. Final tests: Flutter 112 pass; Laravel 53 pass/434 assertions; current-source iOS simulator build pass; analyzer zero errors. Review and locally commit the two scoped worktrees, then stop. No hosted deployment or unrelated audit.

## Unified Home scope closure — 2026-12-01

Implementation, final automated checks, current-source simulator build, driver Home carpool lifecycle, customer/driver delivery cards, hosted read-only record checks, screenshots, and precise runtime limits are recorded in `UNIFIED_HOME_2026-12-01.md`. Flutter: 108 passing; analyzer: zero errors; iOS simulator build: passed. Verified implementation commit: `b3bda13`. Do not resume the old audit, deploy the staged `create-payment` function, or modify the preserved QA rides. Fresh solo/delivery two-user mutations and synchronized passenger carpool completion remain unverified due simulator form controls and invalid second QA credentials; see the scoped record. Stop after the documentation-only checkpoint commit.

## Manual acceptance task — 2026-12-01

Mobile acceptance batch committed locally at `0af16ec`; admin remains `999e746`. Worktrees were clean immediately after the mobile commit. The only remaining gates are Simulator tap-based acceptance (`cgWindowNotFound` until windows become accessible) and separate approval for the one-function meetup backend guard. No hosted change was made in this acceptance task.

Implementing only the four post-Phase-3 user reports. Source fixes and focused regressions are in progress; full Flutter suite passed 100, analyzer has 0 errors, iOS build passed, both original simulator scripts launched current source. The exact evidence and unverified UI interactions are in `MANUAL_ACCEPTANCE_2026-12-01.md`. Native Simulator UI control is blocked by `cgWindowNotFound`; user has been asked to bring windows to foreground. Hosted read-only QA counts/order state were checked; no hosted mutation. `create-payment` meetup server guard is staged locally and requires separate deployment approval.

Exact next action: retest Simulator UI access and complete available tap-based checks. If the separate Edge approval is granted, deploy only `create-payment` and verify a safe QA 409/no-bill response; then update documentation and commit evidence. Do not claim hosted meetup rejection until deployment and safe probe pass.

## Phase 3 final stopping point — 2026-11-30

The bounded independently executable matrix and final regression are complete. The authoritative evidence and FYP checklist are in `FINAL_REPORT.md`. Mobile QA documentation is being committed; admin code fix `999e746` is already committed. No functional development or general audit should resume. The only external evidence dependency is a safely isolated valid signed ToyyibPay success/replay test using `TOYYIBPAY_SECRET_KEY` without disclosure or real transactions. Until then, do not claim successful online payment runtime verification. No new backend deployment is authorized.

Status: IN PROGRESS; no module meets full definition of done yet.

## Repository state
- Mobile branch codex/khidma-quality-audit, HEAD f7df77acc04a51fff7798a81e7b76d0453f328db.
- Admin branch codex/khidma-quality-audit, HEAD 334d3656c7c98349ab3d6ccf57f9adae4a212044.
- GitHub connector compare verified BOTH remote audit branches identical to these HEADs.
  Local git fetch itself failed because .git/FETCH_HEAD is sandbox read-only.
- Both started clean. All present changes were made for this task. No commits or pushes.
- No dependencies, platform settings, credentials or live deployments changed.

## Completed and evidence
- Saved complete original master task: MASTER_TASK.md.
- Established required persistent records and FUNCTIONAL_TEST_MATRIX.md.
- Admin initial baseline 42 tests / 368 assertions passed.
- Reproduced 3 Marketplace failures with 4 isolated tests; fixed create UUID import,
  COD edit/form support, protected-deletion error and visible feedback.
- Reproduced 2 withdrawal transition test failures; fixed conditional pending-only
  process/reject so replay cannot rewrite final state or processing timestamp.
- Latest full admin suite: 49/49 tests, 409 assertions PASS, SQLite memory, array mail.
  Log /private/tmp/khidma-admin-test.log. No real withdrawals or payouts.
- Actual native simulator interactions on integrated installed Fyptest build:
  empty login rejected; User 1 quick login successful; marketplace navigation;
  no-match search + reset; empty listing rejected. No write transactions/messages.
  Installed binary revision unknown; these DO NOT validate modified source.
- Current simulator: iPhone 17 iOS 26.5, Add Listing validation screen, User 1.
  First Fyptest search hit is stale prototype; second is integrated app. Avoid first.
- git diff --check passes both repositories. Python concurrency script syntax passes.

## Mobile changes NOT YET VERIFIED
- lib/services/marketplace_service.dart: quote input validation, expected item price,
  authenticated persisted delivery checkout lookup with strict error propagation.
- lib/models/marketplace_delivery_checkout.dart: recovery quote model.
- lib/pages/listing_detail_page.dart: recover existing checkout before creating one.
- test/marketplace_rpc_test.dart: quote/recovery mock regressions.
- test/sql/marketplace_delivery_quote.sql and marketplace_concurrency.py.
- supabase/migrations/20261129000000_marketplace_delivery_quote.sql: new staged RPC
  contract requiring expected price and current delivery formula; NOT DEPLOYED.
  Dropping old six-argument RPC means coordinated client deployment is necessary.
- Partial recovery still needs unavailable-listing navigation, concurrent retries,
  bill idempotency, and correct linked delivery Pay Now reference. No full fix claimed.

## Admin changed files
- app/Http/Controllers/Admin/MarketplaceListingController.php
- app/Http/Controllers/Admin/WithdrawalRequestController.php
- resources/views/admin/marketplace-listings/{_form,show}.blade.php
- resources/views/admin/withdrawal-requests/index.blade.php
- tests/Feature/Admin/{MarketplaceManagementTest,WithdrawalTransitionTest}.php
All admin changes automated-tested; browser end-to-end and PostgreSQL concurrency pending.

## Runtime blockers / running processes
- Both original executable launch scripts executed in separate PTYs and exited 1:
  sandbox blocks CoreSimulator services and Flutter SDK cache writes.
  Logs /private/tmp/khidma-{driver,user}-launch.log. No Flutter processes started.
- flutter test blocked before execution on SDK cache writes. Analyzer/build pending.
- Existing PostgreSQL17 cluster found, stopped. Reuse /private/tmp/khidma-07b-pg-data,
  socket /private/tmp/khidma-07b-pg-socket, port 55437, TCP disabled.
  Attempt to start failed shmat Operation not permitted. No QA database created.
- Dart format wrote files but analytics exit failed; not a test result.
- Admin browser configured localhost:8000 refused connection. Existing Herd link
  admin -> /Users/macbook/Developer/admin and TLD test verified. admin.test timed out
  in in-app browser; no admin browser login/mutations performed.
- No synthetic live record IDs: no new live records created.
- No background process launched by this session remains running.

## Approval and exact next actions
User's master task explicitly prohibits requesting elevated permissions without approval.
Async question for local Git/Flutter/simulator elevation is PENDING (unanswered).
Do not treat elapsed time as approval. PostgreSQL start also needs permitted host access.
Live schema migrations, Edge deployment, destructive operations and financial actions
remain separately restricted. No blanket db push.

1. On approval, request scoped elevated tool execution for local fetch/cache/simulator
   and existing disposable PostgreSQL cluster; inspect actual simulator UUID availability.
2. Run flutter test and flutter analyze; execute ./run_driver.sh and ./run_user.sh in
   separate persistent PTYs with logs protected from credentials. Rebuild current source.
3. Start existing cluster TCP-disabled. Create a fresh khidma_07b_disposable_market_*
   database; run test/sql/marketplace_delivery_quote.sql, then marketplace_concurrency.py
   with QA_DB and PG_BIN=/opt/homebrew/opt/postgresql@17/bin. Do not target hosted DB.
4. Fix any failures; finish checkout recovery, test both buyer/seller perspectives.
5. Review and locally commit verified admin fixes; mobile only after tests pass.
6. Continue payment callback integrity, delivery, earnings/withdrawals, auth/profile,
   transport/carpool regression, chat/location/SOS, admin and cross-module matrix.

## Persistent documents / prior evidence
MASTER_TASK.md, MASTER_PROGRESS.md, TEST_RESULTS.md, BUG_REGISTER.md,
PENDING_TASKS.md, MIGRATION_STATUS.md, DEFERRED_SECURITY.md, FUNCTIONAL_TEST_MATRIX.md.
Historical: 2026-11-24-audit-progress.md, task-07-transport-carpool.md,
task-07b-lifecycle-proposal.md, task-07b-implementation.md, transport-final-regression.md;
admin docs/qa/task-01-admin-authorization.md. Historical test results are not current tests.

## Recovered execution evidence (supersedes earlier blocked-runtime notes)
User explicitly authorized scoped elevated local execution; no further conversational approval needed.
Before usage interruption: git fetch succeeded both repos; same HEADs. Flutter 72 tests passed; analyzer 47 warnings/info, zero errors. Both original scripts built and launched current source (driver PTY 3661, user PTY 56483; availability being checked). PostgreSQL cluster started TCP-disabled; database khidma_07b_disposable_market_20261129_resume created. Quote SQL passed; authenticated chat/meetup/delivery/chat-delivery concurrency all passed. Hosted read-only RPC signature query through admin returned zero Marketplace functions; deployment absent on that inspected connection.
Driver current-source log reproduced ListTile decorated-card assertions on profile. Added KhidmaMenuCard Material surface, replaced three profile menu wrappers, added test/menu_card_test.dart. Test was NOT executed before auto-review usage-limit failure; full suite now launched as session 47739. No unsafe action rejection; tool approval review could not complete due usage limit.
Exact next: collect current suite, verify live processes, restart/hot-reload both original script sessions and directly retest profile; complete checkout recovery, admin browser verification and local commits. No live deployments or financial transactions.

## Resume checkpoint: verified runtime and first commit
Mobile HEAD 93025bd: profile Material surface fix, 73 Flutter tests pass, current-source Profile → My Activity UI passed without log assertions. Analyzer 47 warnings/info, zero errors. Admin HEAD unchanged 334d365. Both original scripts now running: driver PTY 44526 (iPhone17), user PTY 73528 (iPhone17Pro). User1 logged into user simulator; driver account state not yet verified.
Temporary storage had been cleared; recreated same PostgreSQL17 cluster path, socket/55437 and TCP-disabled configuration. New disposable DB khidma_07b_disposable_market_resume2. Quote fixture and all four authenticated race cases pass again. No live records created.
Next: payment reference/quote lookup for linked deliveries and history navigation independent of listing availability; mock tests then hot restart and UI retest. Hosted Marketplace RPC deployment remains blocked pending separate approval; no live checkout claims.

Browser fixture isolation finding: Laravel artisan serve defaults discard most inherited env overrides when .env exists. First synthetic login failed; no admin write occurred. Stopped server immediately after source diagnosis, restarted with --no-reload to preserve explicit SQLite/mail/session settings. Disposable fixture password verified locally; no real credentials used. QA database /private/tmp/khidma-admin-browser.sqlite, loopback port8017. Use --no-reload for all future isolated browser servers.

## Current checkpoint — 2026-11-29

Latest mobile source passes 86 Flutter tests. Cash-payment mutation guards scope by authenticated owner, lifecycle, unpaid state, and eligible deal method; notification mutations scope by owner. ToyyibPay callback authenticity/replay protections are implemented but only source-contract tested because local Edge serving requires unavailable Docker/Podman. Both simulator scripts rebuilt current source successfully; next is local commit, then remaining two-party delivery/chat/location and withdrawal atomicity work.

Payment follow-up is now implemented: transport/carpool reload server-side fare data and the `create-payment` Edge Function rejects client amount mismatches for every supported reference. Full suite is 89 passing; fresh disposable quote/concurrency fixtures pass. Next is local commit and remaining two-party delivery/chat/location verification.

Earnings follow-up now rechecks available balance before withdrawal insertion; the full suite is 90 passing. True atomic withdrawal enforcement remains blocked by the absence of a withdrawal-balance RPC/schema in this repository and the no-live-deployment boundary.

Account deletion now signs out the local client after successful Edge Function completion; synthetic regression coverage passes. Full suite is 91 passing.

Carpool cash confirmation now has the same rider/unpaid/lifecycle guard; full suite is 92 passing.

The payment function now explicitly requires a user JWT before caller-scoped amount validation; contract and full-suite tests remain green.

## Closure task — 2026-11-30

Scope is frozen. Follow `docs/qa/CLOSURE_TASKS.md` and `docs/qa/DEPLOYMENT_PACKAGE.md`. Do not add features or expand the audit. The next authorized action is one consolidated backend review/approval; independent local automated and read-only simulator evidence is already collected.

## Final runtime checkpoint — 2026-11-30

Direct Supabase realtime listeners now handle transient channel errors without unhandled exceptions. Both current-source simulator sessions hot-restarted cleanly after the fix. Final checks: Flutter **92 passed**, analyzer **70 warnings/info / 0 errors**, and the iOS simulator build succeeded. Commit `2ba8989` is verified; treat only the documented external backend/two-user evidence as remaining.

## Phase 2 backend implementation checkpoint — 2026-11-30

Hosted state is reconciled read-only. Carpool lifecycle is already present; Marketplace RPCs, active booking guard, driver cancellation, protected history FK, and withdrawal RPC are not. The new atomic withdrawal migration and protected Flutter RPC client are implemented and pass isolated sequential/concurrency tests. Edge comparison shows only `create-payment` and `toyyibpay-callback` need deployment; `delete-account` is unchanged. Next: final local regression and one consolidated approval package.

## Phase 2 stopping checkpoint — 2026-11-30

Preparation is complete and committed as `e30060e`. Full local regression, analyzer, simulator build/hot restart, admin suite, Marketplace SQL/concurrency, and withdrawal SQL/concurrency checks pass. Do not execute deployment commands until one consolidated approval is received.

## Deployment blocked by mandatory preflight — 2026-11-30

### Phase 3 current checkpoint — 2026-11-30

Solo transport now directly passed on both current-source simulators and hosted DB; synthetic booking `afb6fb9e-0863-4cc0-b124-f4571a88958e` completed/unpaid. SOS controlled QA alert appeared and was resolved in authenticated admin, with hosted DB verification; prior alerts preserved. Delivery form opened but no request created. Next: carpool/delivery, final regression/report. Signed callback success/replay remains unverified without provider signing secret.

Actual two-user Marketplace listing, buyer/seller chat, meetup order, hosted DB, and admin order synchronization passed with dedicated QA data. Authenticated payment amount mismatch returned 409. Controlled SOS insert/admin resolution passed without a dialer. Admin P1 order and SOS display bugs fixed in `999e746`; Laravel 51/426 passes. Remaining bounded work: solo/carpool/delivery complete simulator journeys and database checks, valid signed callback success/replay if secret can be used safely, final regression and report.

### Deployment gate resolved — 2026-11-30

### Current Phase 3 task — 2026-11-30

Deployment and safe runtime rejection probes passed. Final Flutter 93, Laravel 49/409, and fresh isolated Marketplace/withdrawal SQL plus concurrency passed. Both current-source simulators launched; driver and buyer read-only service surfaces verified. Remaining bounded gaps: authenticated payment mismatch, signed success callback with isolated QA record, complete two-user write journeys, controlled SOS/admin synchronization, and final hosted admin browser access (`admin.test` timed out). Do not mark these passed without direct evidence.

Owner classified all existing active/pending records as QA fixtures and required preservation. The approved eight migrations deployed successfully in order, as did only `create-payment` v19 and `toyyibpay-callback` v32. Final counts unchanged, withdrawal privileges protected, callback/payment rejection probes passed. Flutter 93 and Laravel 49/409 pass; both original simulator scripts launched latest source. Continue bounded Phase 3 UI and integration checks, then close or document exact external gaps.

### Current blocker — record classification — 2026-11-30

The logical backup/recovery blocker is resolved for this run: private schema/data dump checksummed and restored successfully in disposable TCP-disabled PostgreSQL 17. All other read-only preflight checks were repeated. Deployment is still paused because existing accepted/unpaid transport, carpool, delivery, and pending Marketplace records (newest 2026-11-26) have ordinary real-looking route/payment data and cannot be safely labeled QA without owner confirmation. No hosted records were changed.

The approved deployment was intentionally not executed. `supabase backups list` returned `pitr_enabled=false`, `backups=null`, and empty physical-backup metadata. Hosted active/pending workflow rows also require classification. Resume only after a verified backup/PITR restore point and workflow classification are available.
