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

## Authentication modes and QA accounts — 2026-12-04

The scoped authentication implementation, two new hosted synthetic accounts, three-simulator evidence and limitations are recorded in `AUTH_MODES_2026-12-04.md`. Both new accounts have confirmed, distinct Auth IDs and role 1 profiles. Quick credentials are only in ignored local `dart_defines.json`; production default is off. Flutter 117 tests pass, analyzer has zero errors, and iOS simulator build passes. The scoped source/tests/docs and tested preexisting `run_user3.sh` are committed locally; `dart_defines.json` is excluded. No hosted migration, Edge deployment, push or merge. This scope is closed.

## Carpool policy scope — 2026-12-03

The scoped five-minute join and warned late-leave implementation is locally complete and committed; exact evidence and the single pending migration package are in `CARPOOL_POLICY_2026-12-03.md`. Flutter 114 tests, local PostgreSQL lifecycle/concurrency tests and iOS simulator build pass; analyzer has zero errors. Both original simulator scripts launched current source; passenger UI confirmation was observed without changing the existing hosted booking. **New-policy hosted two-user runtime verification requires separately approved deployment of `20261203000000_carpool_join_leave_window.sql` and was not claimed.** No hosted change or payment-function deployment occurred. Next action after explicit approval: preflight and deploy only that migration, then run the pending hosted two-user cases. Stop this local scope now.

## Targeted UI refinement — 2026-12-03

The four scoped UI changes, actual simulator and authenticated admin browser evidence, final automated results, and exact limits are in `TARGETED_UI_2026-12-03.md`. Admin changes are committed locally at `15aaccc`; mobile changes are pending the final local commit. Flutter 112 tests, iOS simulator build, and Laravel 53 tests/434 assertions pass; analyzer has zero errors. Driver Home carpool post/start/complete/removal/history, passenger Past classification, and admin full UUID copy were directly verified. Read-only hosted SQL confirmed tagged QA ride `ab444c8d-e8d4-4c48-b367-183b0471b7f7` completed. Do not deploy the staged payment function, run migrations, push, merge, or modify unrelated records. Commit mobile, then stop.

## Unified Home dashboard work in progress — 2026-12-01

The scoped outcome and evidence are in `UNIFIED_HOME_2026-12-01.md`; the verified implementation is committed locally at `b3bda13`. Both original simulator scripts built current source and remained live at final regression; the user simulator was relaunched once after shutdown. Final Flutter suite **108 passed**, analyzer **zero errors** (22 warnings, 56 info), and current-source iOS simulator build **passed**. Driver Home carpool Start/Complete/automatic removal/history and hosted `completed` state were verified on dedicated ride `5ba7e59b-af18-4781-9775-c00a49dd5e99`. User1 joined earlier ride `b0ad7f1d-0a84-468d-9bd8-ba7a4e72b6ea` with booking `bc2a228f-26b5-45fa-ba44-6da489872257`, but that ride expired between sessions and was preserved. Simulator form focus/capture and invalid user2/driver2 fixtures limited fresh two-user solo/delivery and carpool completion cases; those are **not** claimed as passed. Existing accepted delivery cards and mandatory shopping steps were verified directly. No hosted change was made; the staged prior `create-payment` source must not be deployed under this task. Stop work under this request after the documentation-only checkpoint commit.

New user scope: centralize active customer bookings and assigned driver jobs across solo transport, carpool, and all delivery categories. Starting from clean mobile `86f3c51` and admin `999e746`. No hosted changes or deployments. `HomeActiveDashboard` now owns cached streams for customer solo/delivery/carpool and driver solo/delivery/carpool, filters by authenticated ownership, and renders `TripCardShell` consistently. Existing solo card/actions were exported; driver discovery was removed from Home (remains in driver hub); new delivery and carpool driver cards call existing protected services and keep shopping approval/receipt steps in detail. Role/account switching resets the dashboard key. Targeted dashboard, delivery lifecycle, and prior acceptance widget tests passed 18/18. Full suite/analyzer/build/simulator runtime and hosted verification remain pending for this new scope.

This earlier implementation checkpoint is superseded by the scoped outcome above. The separate earlier `create-payment` deployment request has not been approved by this task; do not deploy it.

## Manual acceptance fixes checkpoint — 2026-12-01

Local acceptance implementation and evidence are committed at mobile `0af16ec`; admin remains `999e746`. Both worktrees were clean immediately after that commit. Separate approval for deploying only `create-payment` was requested asynchronously. Simulator UI window access remains pending; no hosted change has been made in the acceptance task.

Scope is limited to the four newly reported acceptance issues. In-progress mobile changes: carpool discovery now filters all roles through status, seats, departure and owner ID; driver-owned rides appear under My Carpool Rides Active/History; Home watches delivery and joined carpool bookings with shared trip cards; meetup checkout/order surfaces show direct seller payment and the client blocks bill creation; a server guard is staged in `create-payment` source but is **not deployed**; monetary summary rows adapt to narrow width. Existing records and hosted code have not been modified in this task.

Targeted tests pass; full Flutter suite passes 100/100 (`/private/tmp/khidma_acceptance_flutter_test_final.log`). Analyzer has 0 errors and 71 warning/info diagnostics (`/private/tmp/khidma_acceptance_analyze_final.log`); no new warnings in the added components. Original `./run_driver.sh` and `./run_user.sh` rebuilt/launched current source in separate persistent sessions (98243/67354). Current-source screenshots are in `docs/qa/screenshots/`; Home delivery summaries visibly matched hosted QA states. Native UI control returns `cgWindowNotFound`, so tap-based acceptance cases are not yet verified. Read-only hosted query confirmed 4 open but expired carpool rides, 2 completed, 5 cancelled; 5 accepted and 1 finding delivery; 1 meetup Marketplace order. Existing unrelated rows were untouched.

Exact next action: complete tap-based acceptance if Simulator windows become accessible; if the separate Edge approval arrives, verify target/version, deploy only `create-payment`, run the safe QA 409/no-bill probe, and update evidence. Otherwise document the exact pending action. Do not claim hosted backend rejection until deployed.

## Final Phase 3 handover — 2026-11-30

The independently executable frozen core journey matrix is complete. `FINAL_REPORT.md` is the authoritative closure report, including actual simulator/hosted evidence, final regression, FYP checklist, and explicit unverified cases. Admin code fixes are committed at `999e746`; mobile Phase 3 documentation is committed in the final local QA commit (inspect `git log -1`). Both remote tracking branches were fetched and had no new changes. No new backend deployment, real payment/payout, emergency call, destructive operation, push, or merge was done in Phase 3.

Exact future action only if the deployment owner wants the outstanding payment evidence: provide a safe isolated callback signer for `TOYYIBPAY_SECRET_KEY` and a dedicated QA record, then verify valid success, linked-delivery transition, and repeated/concurrent callback idempotency without exposing the secret or touching genuine financial data. This is an external test dependency, not permission for further general development. Advanced security remains separately deferred. Stop the functional audit.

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

## Resume checkpoint — 2026-11-29 current source

- Mobile batch passes **86 Flutter tests**; analyzer has no errors (70 warnings/info remain after current formatter diagnostics).
- Added authenticated/lifecycle guards for transport, delivery, Marketplace seller cash confirmation, and notification mutations, with regression coverage.
- ToyyibPay callback now requires POST, validates the documented MD5 callback hash, ignores replayed/non-payable states, and only resets linked Marketplace delivery from `pending_payment`. Source contract test passes. Local Edge serving is blocked by unavailable Docker/Podman; no deployment was attempted.
- `./run_driver.sh` and `./run_user.sh` rebuilt current source successfully on iPhone 17 and iPhone 17 Pro. User simulator visibly reached Home → Profile; no new runtime assertion was observed during smoke navigation.
- Admin remains at `fea72fb`; prior 49 tests/409 assertions and isolated browser CRUD/history-protection verification remain valid. Admin worktree is clean.

Exact next action: commit this mobile batch after final diff review, then continue two-party delivery/chat/location and earnings atomicity checks. Do not deploy migrations or Edge Functions.

## Payment source checkpoint — 2026-11-29

- Transport and carpool payment links now reload the authenticated booking/ride rows, validate unpaid lifecycle state, and calculate the amount from server-side fare/seat data before opening ToyyibPay.
- `create-payment` now validates the caller-scoped server-side amount for transport, carpool, delivery, and Marketplace references before bill creation; mismatches return 409. Contract coverage and client payment tests pass.
- Full mobile suite after this change: **89 tests passed**. Both simulator PTYs hot-restarted current source successfully.
- Fresh disposable PostgreSQL database `khidma_07b_disposable_market_resume3` passed Marketplace quote SQL and all four authenticated concurrency races. TCP remained disabled; no hosted state changed.

Exact next action: commit this payment batch, then continue delivery/chat/location multi-user checks and document any schema-dependent withdrawal atomicity blocker.

## Earnings checkpoint — 2026-11-29

- `requestWithdrawal` now re-reads current paid/completed earnings and pending/processed withdrawals before inserting, rejecting requests above the current available balance. Regression coverage passes.
- Full mobile suite is now **90 tests passed**. This is a client-side race mitigation only; no withdrawal balance RPC/schema exists in the repository, so atomic concurrent enforcement remains explicitly pending and no hosted migration was attempted.

Exact next action: commit the earnings guard, then continue independent two-party delivery/chat/location and admin/cross-module checks.

## Account lifecycle checkpoint — 2026-11-29

- Successful account deletion now clears the local Supabase auth session after the Edge Function succeeds; regression coverage verifies the user is signed out.
- Full mobile suite is **91 tests passed**. No live account deletion was performed; only a synthetic local HTTP client was used.

Exact next action: commit the account lifecycle guard, then continue remaining direct multi-user and cross-module verification.

## Carpool payment checkpoint — 2026-11-29

- The remaining `CarpoolService.markBookingAsPaid` direct update is now scoped to the authenticated rider, unpaid state, and accepted/completed booking status.
- Targeted carpool tests and the full mobile suite pass: **92 tests passed**.

Exact next action: commit this final payment-ownership guard, then continue unresolved two-party delivery/chat/location and cross-module evidence.

## Final payment-auth checkpoint — 2026-11-29

`create-payment` now requires `withSupabase({ auth: "user" })`, ensuring its server-side fare lookup uses the caller's RLS identity. Contract test and the complete **92-test** mobile suite pass. No Edge Function was served or deployed because Docker/Podman remains unavailable.

## Final closure checkpoint — 2026-11-30

- Closure scope is frozen. The finite remaining list is in `docs/qa/CLOSURE_TASKS.md`; the consolidated deployment/review package is `docs/qa/DEPLOYMENT_PACKAGE.md`.
- No new P0/P1 code defects were found in the committed implementation. Remaining P0/P1 items are external: approved backend rollout/runtime verification, atomic withdrawal enforcement absent from the repository, and one controlled two-user core-journey matrix after the backend target is available.
- Current mobile branch is clean and 10 commits ahead of its remote tracking branch. Admin is clean and one commit ahead. No force push, merge, live deployment, real payment, payout, SOS call, or destructive live operation was performed.
- Driver simulator was switched to the approved synthetic `driver1` account and visibly showed Driver role, active status, earnings, withdrawal history, and the delivery/ride service surfaces. User simulator remains available on the separate iPhone 17 Pro window.

Stopping condition is now explicit: after one consolidated deployment review/approval and the bounded two-user matrix, either close the project or document the exact external blocker; do not begin another general audit.

## Realtime closure checkpoint — 2026-11-30

- Final current-source hot restart on both simulators exposed repeated unhandled `RealtimeSubscribeException(channelError)` failures from direct realtime listeners. The banner notification/offer subscriptions, driver availability count, and activity snackbar listener now consume transient channel errors without escaping into the app zone.
- Both simulators were hot-restarted after the fix with no realtime exception output; only expected GPS location logs remained. Final mobile evidence: `flutter test` **92 passed**; `flutter analyze` **70 warnings/info, zero errors**; `flutter build ios --simulator --no-codesign` succeeded and produced `build/ios/iphonesimulator/Runner.app`.

Verified commit: `2ba8989` (`Guard realtime listener errors during simulator sessions`). Stop functional expansion. Remaining closure work is the external consolidated backend review/approval and the bounded two-user matrix against the approved backend target.

## Phase 2 backend checkpoint — 2026-11-30

- Read-only hosted target confirmed: Supabase project `hxrhegbxpigijevoxydj`, `ACTIVE_HEALTHY`, PostgreSQL 17.11. The migration-history schema/table is absent, so reconciliation used actual hosted definitions.
- Hosted carpool join/lifecycle objects are compatible with migrations 1–2 and were not replayed. Driver cancellation, active transport guard, Marketplace RPCs, quote RPC, protected order-history FK, and atomic withdrawal RPC are absent or incompatible as documented in `docs/qa/DEPLOYMENT_PACKAGE.md`.
- Hosted Edge source comparison: `create-payment` v18 and `toyyibpay-callback` v31 are stale; `delete-account` v7 matches local source. No deployment occurred.
- Added staged migration `20261130000000_atomic_withdrawal.sql`; Flutter now calls protected `request_withdrawal` and `cancel_withdrawal` RPCs instead of direct withdrawal writes. Disposable sequential and concurrent PostgreSQL fixtures pass.

Exact next action: run the full local regression suite and reconcile the final package diff; then present one consolidated approval request for migrations 3–10 and the two stale Edge Functions. Do not deploy before explicit approval.

## Phase 2 preparation complete — 2026-11-30

Commit `e30060e` contains the protected withdrawal implementation, SQL/Python concurrency fixtures, safe Marketplace quote migration drop, and reconciled deployment package. Final local evidence is recorded in `TEST_RESULTS.md`. No live migration or Edge deployment has occurred.

Approval boundary: one consolidated approval is now required for migrations `20261126000000` through `20261130000000` (with migrations 1–2 skipped as already compatible), plus Edge Functions `create-payment` and `toyyibpay-callback`. Approval must confirm a current backup/PITR restore point and the 6-order/2-linked-delivery FK preflight before execution.

## Controlled deployment gate — 2026-11-30

### Phase 3 authenticated admin and two-user checkpoint — 2026-11-30

### Phase 3 solo and SOS checkpoint — 2026-11-30

### Phase 3 carpool and delivery checkpoint — 2026-11-30

- Both repository worktrees are clean at mobile `fdb8d66` and admin `999e746`; the admin display fixes are committed and browser retested.
- Current-source iPhone 17 driver and iPhone 17 Pro user completed a dedicated synthetic carpool: driver posted, user joined one seat, driver started and completed. Both screens showed completed/unpaid. Hosted ride `09fbfc42-c239-44d8-b521-5940afe7e5ee` and booking `de2057c2-c5a1-4e19-9e18-097900b7c836` are completed/unpaid; 2/3 seats remained.
- User submitted a dedicated synthetic parcel via app, driver accepted in Driver Hub, started, then completed. User screen updated to `Delivery completed`. Hosted delivery `9ec7a657-6ac5-46df-b9da-f6909a516d0e` is completed/unpaid, fare RM 12.20, assigned to driver1. No physical collection or payment occurred.
- Exact next: verify location synchronization if possible with a dedicated active QA booking, finish remaining bounded matrix checks, run final automated/SQL/build regressions, then write `FINAL_REPORT.md` and commit documentation. Valid signed payment callback success/replay still lacks safely accessible signing secret and must be reported as an external limitation.

After admin fix `999e746`, full Laravel suite passed 51 tests/426 assertions and live admin browser retest showed the QA order's buyer, listing, seller, and RM 1.00 total. SOS queue now shows actual user/coordinates/reference/status. Created one controlled authenticated `qa_simulation` alert without invoking the dialer; it appeared in admin and only that QA alert was resolved. Hosted PostgreSQL verified alert `c22d56f2-0a3d-4996-9de9-cf9fab035a48` resolved with timestamp; prior three remain pending.

Two-user solo QA journey completed directly in the original simulators: user1 requested 2 Jalan Putra 1/17 to UiTM Segamat (RM 27.48), driver1 received notification and accepted in Driver Hub, started and completed trip. Hosted booking `afb6fb9e-0863-4cc0-b124-f4571a88958e` is `completed`, `unpaid`, driver assigned. No money moved. User delivery parcel form was opened but location selection was not completed; no delivery record was created. Next: carpool/delivery two-user journeys, final regression, and `FINAL_REPORT.md`. Signed callback success/replay still lacks a signing secret in safe QA tooling.

User manually authenticated the actual Laravel admin browser at `127.0.0.1:8017`; it reads the hosted KHIDMA data (dashboard 5 users/2 drivers/47 transport bookings before new QA records). A dedicated driver1 listing `6d1e61f9-cd50-4923-8ff6-9752641adb73` was posted via iPhone 17 and appeared on user1's iPhone 17 Pro. Buyer/seller exchanged two synthetic Marketplace messages; seller inbox and buyer chat both showed them. Buyer confirmed a meetup purchase (no provider bill): order `eec9ced4-8d68-4f93-965b-55c36803bc7b` is pending/unpaid, amount RM 1.00, linked to the QA listing in hosted PostgreSQL.

Authenticated `create-payment` mismatch on an existing QA order returned 409 without a bill. Invalid callback signature returned 401 previously; a valid signed callback remains unavailable because the ToyyibPay signing secret is not available locally. Do not disclose it or claim success/replay behavior as runtime verified.

Actual admin browser exposed two P1 schema display defects: Marketplace Orders showed blank people/product and RM 0.00, and SOS Alerts showed blank rows. Fixed relationships/amount and SOS hosted field mapping/one-way resolution in admin commit `999e746`. Full Laravel suite now 51 tests/426 assertions. Browser retest displayed the QA order correctly. A controlled authenticated SOS REST insert with synthetic reference `7d51e767-55cc-4808-9f3a-985f58e51b5b` appeared in admin and only that QA alert was resolved; three earlier alerts remained pending. No dialer, real call, or external notification was triggered.

Next: complete bounded solo/carpool/delivery simulator journeys and hosted record checks, then final regression and `FINAL_REPORT.md`. Do not repeat backend deployment.

### Approved deployment execution — 2026-11-30

### Phase 3 bounded regression checkpoint — 2026-11-30

Fresh disposable local PostgreSQL tests passed Marketplace quote and four concurrency races, plus withdrawal sequential and concurrent overdraw. Both current-source simulator sessions are live (driver PTY 31422, user PTY 1814). Direct UI evidence: driver Marketplace/profile/earnings; buyer profile, ride history, Marketplace Buying, and seller chat opening. No live financial, SOS, or chat write occurred. Laravel 49/409 and Flutter 93 passed. `admin.test/admin` browser navigation timed out; earlier isolated admin browser CRUD verification remains recorded. Signed success callback, authenticated fare mismatch, and full two-user write journey matrix remain unverified. Do not declare final project closure until bounded gaps are completed or explicitly accepted as external blockers. Exact next action: test those remaining flows with designated synthetic QA records and accessible admin UI, then issue closure report.

Owner confirmed all existing active/pending records are QA fixtures and instructed preservation. The verified manual backup remained available with matching SHA-256 hashes. Final preflight: target `hxrhegbxpigijevoxydj` healthy PostgreSQL 17.11; 6 Marketplace orders, 2 linked deliveries, 0 null listing IDs, 6 delivery requests, and 2 cancelled withdrawals. Applied exactly eight approved migrations (`20261126000000` through `20261130000000`, omitting already compatible carpool join/lifecycle), each transactionally and verified after execution. Deployed only `create-payment` v19 and `toyyibpay-callback` v32; `delete-account` remains v7. Reloaded PostgREST schema. Final counts unchanged; listing FK is RESTRICT; both booking triggers exist; authenticated direct withdrawal INSERT/UPDATE are revoked and RPC execution granted. Safe hosted probes: callback GET 405, invalid hash 401, anonymous payment 401. Flutter 93 tests passed; Laravel 49/409 passed; analyzer 70 warnings/info and zero errors. Both original simulator scripts rebuilt and launched current source on iPhone 17 and iPhone 17 Pro; driver Marketplace/profile surfaces loaded. No real payment, withdrawal, or SOS was triggered. Exact next: complete bounded two-user/core journey checks and admin UI; fix only observed P0/P1 issues, then closure report.

### Backup and classification checkpoint — 2026-11-30

- Created private logical backup `/private/tmp/khidma-manual-backup.sh8Ejw/`; schema/data hashes are recorded in `DEPLOYMENT_PACKAGE.md`.
- Restored and verified in disposable TCP-disabled PostgreSQL 17 database `khidma_backup_restore_20261130102929`: 29 public tables, 20 public functions, 6 Marketplace orders, 2 withdrawals.
- Repeated hosted preflight: target identity, PostgreSQL 17, RLS, constraints, triggers, RPC signatures, Edge versions, secret names, and record counts are read-only verified. Hosted listing FK remains CASCADE; protected RPCs remain absent; only cancelled withdrawals exist.
- Existing active/pending rows remain unclassified: 36 transport-filter matches, 6 carpool bookings, 5 delivery requests, 6 pending Marketplace orders, newest 2026-11-26. Routes/payment states look like ordinary user data, so no safe QA classification can be inferred.
- Exact next action: obtain one consolidated owner confirmation whether these rows are disposable QA fixtures or must be preserved as genuine workflows. Do not execute migrations or Edge deployments until recorded.

The user approved deployment, but mandatory preflight failed: Supabase backup metadata reports PITR disabled, no listed backup, and no physical-backup timestamps. Existing active/pending transaction rows are also present and not yet classified as QA versus genuine workflows. Per the approval boundary, deployment stopped before any hosted write. Exact next action: establish/verify a recoverable backup or PITR point and classify active/pending rows, then rerun the full preflight before executing the approved package.
