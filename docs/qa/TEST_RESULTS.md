# Test results — current session

## Authentication modes — 2026-12-04

Flutter full suite: **117 passed**. Analyzer: **zero errors**, 79 warning/info diagnostics. Current-source iOS simulator build: passed. Both default-off and demo-enabled mode switch widget runs passed. Three original simulator scripts launched simultaneously; direct UI checks passed for User 3 registration, User 2 normal and Quick Login, User 3 Quick Login, logout/account switching, invalid password overlay, roles, and hot-restart persistence. Read-only Auth/profile join confirmed User 2 and User 3 have distinct confirmed accounts and role 1 profiles. Details and limits: `AUTH_MODES_2026-12-04.md`.

## Carpool join/leave policy — 2026-12-03

Complete Flutter suite **114 passed**. Analyzer **zero errors**, 79 warnings/info. Current-source iOS simulator build passed. Isolated TCP-disabled PostgreSQL migration, lifecycle, exact cutoff and concurrency tests passed in disposable database `khidma_07b_disposable_carpool_policy4`. Both original simulator scripts built and launched current source; passenger detail and non-late leave confirmation were observed without changing the hosted booking. New-policy hosted two-user behavior remains unverified until the single pending migration is separately approved and deployed. Details: `CARPOOL_POLICY_2026-12-03.md`.

## Unified Home final regression — 2026-12-01

Flutter **108/108 passed** (`/private/tmp/khidma-unified-final-test.log`). Analyzer **zero errors**, 22 warnings and 56 info diagnostics (`/private/tmp/khidma-unified-final-analyze.log`); it exits 1 for non-error diagnostics. Current-source iOS simulator build **passed** (`/private/tmp/khidma-unified-final-build.log`). Both original script sessions remained live. Direct simulator evidence, hosted QA record states, screenshots, and bounded unverified cases are in `UNIFIED_HOME_2026-12-01.md`.

## Manual acceptance run — 2026-12-01

The scoped acceptance results and evidence levels are in `MANUAL_ACCEPTANCE_2026-12-01.md`. Full Flutter suite: 100 passed. Analyzer: 0 errors, 71 warning/info diagnostics. iOS simulator build passed; original driver/user scripts rebuilt and launched the modified source. Current-source Home delivery summaries visibly matched read-only hosted QA rows. Carpool discovery/driver management, checkout, and lifecycle taps were not directly exercised because Simulator UI automation returned `cgWindowNotFound`; related local regressions passed. Hosted meetup order remained pending/unpaid. The meetup server guard is local source only and requires a separate Edge deployment approval.

## Authoritative Phase 3 final regression — 2026-11-30

- Flutter: 93 tests passed (`/private/tmp/khidma-phase3-flutter-test.log`). Analyzer: 0 errors, 70 warning/info diagnostics (`/private/tmp/khidma-phase3-analyze.log`). Current-source iOS simulator build passed (`/private/tmp/khidma-phase3-ios-build.log`).
- Laravel: 51 tests passed, 426 assertions (`/private/tmp/khidma-phase3-admin-test.log`). Admin browser directly displayed the corrected Marketplace order and SOS queue after commit `999e746`.
- Fresh TCP-disabled PostgreSQL 17 disposable databases: Marketplace sequential/quote, four authenticated checkout races, withdrawal sequential, and concurrent overdraw serialization passed. See `FINAL_REPORT.md` for database names.
- Current-source dual simulators: dedicated solo, carpool, parcel delivery, two-way Marketplace chat, and dynamic live GPS marker/ETA passed. Controlled SOS was inserted through an authenticated data path without invoking the dialer, then displayed/resolved in the authenticated admin browser. Hosted rows and payment states were checked; see `FINAL_REPORT.md` for IDs.
- Hosted safe payment probes: anonymous create-payment 401, authenticated amount mismatch 409 before bill creation, callback GET 405, invalid hash 401. Signed success/replay/linked-delivery mutation was not runtime tested because the isolated QA signer lacks `TOYYIBPAY_SECRET_KEY`.
- Synthetic RM1,000 withdrawal form submission was rejected; hosted driver1 withdrawal count for the day was zero. No payout, payment, emergency call, or unrelated hosted record mutation occurred.

| Check | Environment | Actual result | Status |
|---|---|---|---|
| Flutter baseline | local SDK | SDK cache permission denied before tests | BLOCKED |
| Simulator inventory | xcrun simctl | CoreSimulator connection denied/unavailable | BLOCKED |
| Remote comparison | both repositories | FETCH_HEAD write denied | BLOCKED |

Historical tests are recorded in the existing QA documents; not rerun yet.

## Checkpoint 2 — 2026-11-29

Admin isolated baseline: 42/42 tests, 368 assertions pass (SQLite memory; mail array).
Log: /private/tmp/khidma-admin-test.log. Initial invocation from mobile cwd failed
before execution (artisan missing); corrected cwd succeeded.
Original run_driver.sh and run_user.sh executed in separate PTYs; both exited 1
because CoreSimulator/SDK cache access is sandbox-blocked. Logs:
/private/tmp/khidma-driver-launch.log and /private/tmp/khidma-user-launch.log.
PostgreSQL 17 existing cluster start attempted with TCP disabled and expected socket/port;
failed on shmat permission. No server running or disposable database created.
Local elevation question remains unanswered; no escalation requested yet.

Native CUA can access running iPhone 17 (iOS 26.5). Two Fyptest apps installed.
First search result is historical prototype (empty login opens mock home); excluded
from current-project findings. Second is integrated build with quick-login buttons.
Actual interactions on integrated installed build: empty login rejected; User 1
quick-login succeeds; marketplace opens; no-match search shows empty result; Reset
search restores listings; owned sold listing shows history; empty Add Listing rejected.
No records created, edited, bought or deleted. No messages/emails/payments triggered.
Installed binary revision UNKNOWN; these are installed-build checks, not validation
of today's code. Simulator left on Add Listing with validation error.

Local implementation: marketplace service validates delivery fee/destination and
sends expected item price. New staged migration 20261129000000_marketplace_delivery_quote.sql
validates existing delivery formula and stale item price atomically; replaces old
six-argument RPC. Client requires coordinated migration deployment, NOT performed.
Tests added in test/marketplace_rpc_test.dart and test/sql/marketplace_delivery_quote.sql.
Status IMPLEMENTED — NOT VERIFIED. Dart formatter wrote files but returned 255 due
analytics file permission; no successful compile/test claimed. git diff --check passed.
Service formatting unrelated to change was restored to keep diff focused.

Current branches/commits unchanged. No local commit due Git write restriction and
unverified changes. Next: obtain runtime access, execute new SQL and Flutter regressions,
then complete interrupted delivery checkout recovery and concurrent/authenticated tests.

## Checkpoint 3 — admin Marketplace fixes and mobile recovery

Admin regression reproduced 3 failures/4 tests: missing Str import on create,
COD edit rejected, history-protected deletion returned 500. Fixed scoped controller,
COD form selector and visible history error. Four focused tests now pass (13 assertions).
Redirect-following integration verifies actual rendered error and retained order/listing.
An intermediate test made a separate GET after session assertions and lost flash state;
changed it to follow the real redirect. No product assertion weakened.
Full admin rerun recorded separately in /private/tmp/khidma-admin-test.log.
Admin files: app/Http/Controllers/Admin/MarketplaceListingController.php,
resources/views/admin/marketplace-listings/{_form,show}.blade.php,
tests/Feature/Admin/MarketplaceManagementTest.php.
No dependencies installed: historical Boost bootstrap was not necessary for existing
working Laravel setup and conflicts with avoiding unnecessary dependency changes.

Mobile: added MarketplaceDeliveryCheckout model and persisted quote lookup before
new delivery checkout; listing detail can resume payment after interrupted opening.
Lookup errors do not fall through to create. Paid/completed requests do not offer payment.
Additional mock regressions written, not run. Recovery is partial: listing unavailable
navigation, simultaneous retries, provider bill idempotency and linked delivery Pay Now
reference still require work. New Python authenticated concurrency suite prepared;
syntax compile passed, DB execution blocked (shared memory permission).

Current commits unchanged; both repositories now have uncommitted task changes.
No live schema/Edge deployment, no financial transaction, no QA database writes.
Next: full admin result; permission-enabled Flutter/SQL runs and fetch/dual launch;
then recovery/concurrency/payment integrity. Approval question remains pending.

Latest admin complete suite: 49 passed, 409 assertions. Withdrawal reproduction: 2 failed/3 before fix, all pass after fix. Conditional status changes tested with synthetic SQLite only; no PostgreSQL concurrency claimed. Browser localhost refused; Herd admin.test timed out.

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

## 2026-11-29 current verification

- Mobile: `flutter test` **86 passed**; targeted delivery, carpool, Marketplace, notification, and callback-contract tests passed.
- Mobile analyzer: no errors; 70 warnings/info remain after current formatter diagnostics.
- Simulator: both scripts built and launched current source on iPhone 17 and iPhone 17 Pro; user smoke reached Home → Profile.
- Edge callback: source contract test passed; `supabase functions serve` could not run because Docker/Podman is unavailable. No live function/migration deployment.

## Payment follow-up

- Transport/carpool payment reference tests and `create-payment` server-side amount contract test pass.
- Full mobile suite after payment reload changes: **89 passed**.
- Fresh isolated PostgreSQL DB `khidma_07b_disposable_market_resume3`: quote assertions passed; authenticated chat/meetup/delivery/chat-delivery races each produced one consistent order/linkage.

- Earnings: over-balance withdrawal is rejected after re-reading current earnings/claims; targeted and full regression tests pass. Atomic concurrent withdrawal behavior remains unverified by design.
- Auth/profile: successful synthetic account deletion clears the local auth session; full suite remains green at 91 tests.
- Carpool cash payment: rider ownership and lifecycle guard regression passes; full suite is 92 tests.
- Payment function auth contract: `withSupabase({ auth: "user" })` is present before server-side amount lookup; contract test passes.

## Phase 2 backend preflight — 2026-11-30

### Phase 3 direct integration — 2026-11-30

- Two-user solo simulator lifecycle passed: request → driver inbox/Driver Hub → accept → start → complete. Hosted booking `afb6fb9e-0863-4cc0-b124-f4571a88958e` verified completed/unpaid with assigned driver and RM 27.48 fare.
- Controlled QA SOS admin resolve passed in browser; hosted alert `c22d56f2-0a3d-4996-9de9-cf9fab035a48` verified resolved with timestamp, existing three alerts untouched.

- Authenticated QA buyer amount mismatch: deployed create-payment returned HTTP 409; no bill request was made.
- Driver iPhone 17 published dedicated QA meetup listing; buyer iPhone 17 Pro saw it, exchanged two-way chat, and confirmed a pending/unpaid RM 1.00 order. Hosted PostgreSQL verified listing/order and two messages.
- Authenticated Laravel admin browser reflected listing/order. Marketplace Orders display P1 fixed and retested; SOS queue display P1 fixed and retested. Admin commit `999e746`; full suite 51/426 passed.
- Controlled QA SOS record inserted through authenticated app data path, then resolved through admin UI. Three pre-existing alerts remained pending. No emergency dialer or external notification was invoked.
- Valid signed callback success/replay still unverified: signing secret is available to deployed function but not to isolated local test tooling. Do not print or export it.

### Deployment and Phase 3 regression — 2026-11-30

- Eight approved migrations applied in order and verified; final counts 6 Marketplace orders, 2 linked deliveries, 6 delivery requests, 2 withdrawals.
- Hosted create-payment v19 and toyyibpay-callback v32 active; safe rejection probes 401 anonymous payment, 405 callback GET, 401 invalid callback hash.
- Flutter test: 93 passed. Laravel: 49 tests, 409 assertions. Analyzer: 70 warnings/info, zero errors.
- Original driver/user scripts rebuilt and launched current source on both booted simulators. Driver Marketplace and profile/earnings surfaces loaded. Full two-user journey matrix remains in progress.
- Buyer iPhone 17 Pro current-source session showed `user1` profile, ride history, Marketplace Buying orders, and seller chat opening. Driver iPhone 17 showed `driver1` profile, earnings and Marketplace listings. No chat message, payment, payout or SOS action was sent.
- Fresh disposable PostgreSQL 17 final run: Marketplace quote SQL and four authenticated races passed; withdrawal sequential SQL and concurrent overdraw race passed. Databases `khidma_07b_disposable_market_final_104452` and `khidma_07b_disposable_market_withdraw_104452`, TCP disabled.
- Laravel admin 49 tests/409 assertions passed. The earlier isolated localhost browser CRUD/history protection flow remains valid; the final attempt to reach `admin.test/admin` timed out. Hosted admin browser integration is not claimed.
- Signed success callback, authenticated amount mismatch, full two-party write journeys, and controlled SOS/admin synchronization were not executed against hosted QA records; they remain bounded P1 verification gaps. Invalid callback/anonymous payment rejections are runtime verified.

### Manual backup and restore — 2026-11-30

- Private hosted public schema/data logical backup created; SHA-256 verified.
- Disposable TCP-disabled PostgreSQL 17 restore succeeded after local-only role/auth stubs: 29 public tables, 20 public functions, 6 Marketplace orders, 2 withdrawal requests.
- Hosted read-only classification remains unresolved for old accepted/unpaid and pending records; no hosted write or record mutation was performed.

| Check | Environment | Actual result | Status |
|---|---|---|---|
| Flutter regression | current mobile source | 93 passed | PASS |
| Flutter analyzer | current mobile source | 70 warnings/info, 0 errors | PASS — warnings remain |
| iOS simulator build | current mobile source | `Runner.app` built successfully | PASS |
| Dual simulator hot restart | iPhone 17 + iPhone 17 Pro | both restarted current source; no realtime exception output | PASS |
| Laravel regression | admin repository | 49 tests, 409 assertions | PASS |
| Withdrawal SQL fixture | disposable PostgreSQL 17, TCP disabled | sequential assertions passed | PASS |
| Withdrawal concurrency | disposable PostgreSQL 17, TCP disabled | one concurrent request succeeded; one rejected for insufficient balance | PASS |
| Marketplace quote/concurrency | disposable PostgreSQL 17, TCP disabled | quote plus four authenticated races passed | PASS |
| Hosted Supabase inspection | project hxrhegbxpigijevoxydj | read-only schema/functions/policies/Edge versions reconciled; no writes | PASS |
