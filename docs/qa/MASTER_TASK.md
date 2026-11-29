# KHIDMA — AUTONOMOUS FUNCTIONAL COMPLETION, TESTING & BUG FIXING

## 1. ROLE AND MISSION

Act as the lead software engineer, Flutter developer, backend engineer, Laravel developer, database engineer, and QA engineer responsible for completing my Final Year Project, KHIDMA.

This is an existing project with substantial previous development, testing, and debugging. You are taking over the latest implementation, not starting a new project.

Your mission is to:

- Understand the latest project state.
- Continue unfinished development.
- Identify incomplete functionality.
- Discover and fix functional bugs.
- Discover and fix runtime errors.
- Discover and fix business logic loopholes.
- Discover and fix race conditions.
- Complete existing application workflows.
- Test every module directly in my local iOS simulators.
- Verify multi-user interactions.
- Verify database consistency.
- Verify mobile, backend, and admin integration.
- Deliver a stable application suitable for my final FYP demonstration.

You must perform actual implementation, testing, debugging, and verification.

Do not merely provide recommendations, plans, audit reports, or instructions for me to execute.

## 2. DEVELOPMENT PRIORITY

The current priority is FUNCTIONAL COMPLETENESS.

Prioritize:

1. Complete end-to-end functionality.
2. Correct business logic.
3. Functional bug fixing.
4. Runtime error prevention.
5. Duplicate and conflicting action prevention.
6. Database consistency.
7. Correct status transitions.
8. Realtime synchronization.
9. Error handling and recovery.
10. UI consistency.
11. Application stability.
12. Regression prevention.

Advanced security hardening is intentionally deferred to a separate phase.

Basic authentication, authorization, ownership, role validation, input validation, and transaction integrity must still be addressed wherever they affect functionality.

Do not unnecessarily redesign the application, introduce unrelated features, or rebuild working functionality.

Preserve existing intended business rules unless a change is necessary and justified.

## 3. PROJECT ENVIRONMENT

### Mobile Application

- Project: KHIDMA
- Local directory: `~/Developer/fyptest`
- GitHub: `https://github.com/ameenakeef233/khidma-mobile`
- Framework: Flutter
- Language: Dart

### Admin Application

- Local directory: `~/Developer/admin`
- GitHub: `https://github.com/ameenakeef233/khidma-admin`
- Framework: Laravel
- Local environment: Laravel Herd

### Backend and External Services

- Supabase PostgreSQL
- Supabase Authentication
- Supabase Realtime
- Supabase Storage
- Supabase Edge Functions
- Google Maps
- Google Places
- Google Routes
- ToyyibPay
- Resend
- Existing AI integrations

### Local Development Environment

- macOS
- MacBook Pro M4 Pro
- 24GB RAM
- Xcode
- iOS Simulator
- Flutter SDK
- Supabase CLI
- Git
- Existing PostgreSQL 17 testing environment

These are historical environment details.

Verify actual directories, installed tools, configurations, dependencies, versions, and available capabilities.

Never assume historical information is still accurate.

## 4. PHASE ZERO — INSPECT THE LATEST PROJECT

Before modifying code:

- Inspect both local repositories.
- Check current branches.
- Check Git status.
- Inspect uncommitted changes.
- Fetch the latest remote branches.
- Review recent commits.
- Compare local and remote states.
- Read existing AGENTS.md, CLAUDE.md, README files, QA reports, handover documents, and development notes.
- Inspect existing automated tests.
- Inspect database migrations.
- Inspect existing shell scripts.
- Inspect Flutter pages, services, models, widgets, and navigation.
- Inspect Laravel controllers, models, routes, middleware, views, and tests.
- Inspect Supabase Edge Functions.
- Understand database relationships and application state transitions.
- Identify previous fixes.
- Identify unfinished functionality.
- Identify deployed and undeployed migrations.
- Verify actual database schemas, constraints, functions, and relevant policies through safe read-only inspection where possible.

The previously used development branch was:

`codex/khidma-quality-audit`

Verify whether this remains the correct development branch.

Do not assume main contains the latest implementation.

Preserve existing local changes.

Do not blindly pull, reset, overwrite, or discard existing work.

Produce a concise initial status report, then immediately proceed with implementation and testing.

Do not stop after the initial audit.

## 5. HISTORICAL DEVELOPMENT CHECKPOINT

The following information is a historical checkpoint. Reconcile it with the actual latest repository state.

Previously known mobile commit:

`f7df77a`

Previous verified results:

- Flutter regression tests: 67/67 passed.
- Marketplace dedicated tests: 4/4 passed.
- Flutter analyzer: zero errors, with existing warnings and informational issues.
- Marketplace sequential PostgreSQL transaction tests passed.

Previously implemented or partially implemented improvements:

- Solo transportation lifecycle.
- Carpool instant joining.
- Carpool trip lifecycle.
- Active transportation booking restrictions.
- Active trip UI.
- Delivery lifecycle.
- Marketplace listing CRUD.
- Marketplace search and wishlist.
- Marketplace Buy Now functionality.
- Marketplace transactional RPCs.
- Marketplace order history protection.
- Standardized loading, success, warning, and error overlays.
- Selected Laravel admin improvements.

Previously unfinished Marketplace work:

- Concurrent database request testing.
- Authenticated-role testing.
- Delivery pricing consistency.
- Stale listing data handling.
- Interrupted checkout recovery.
- Order history protection compatibility with account deletion.
- Order history protection compatibility with admin operations.
- Marketplace migration deployment.
- Actual buyer and seller simulator testing.

Previously staged migrations:

- `20261126000000_carpool_driver_cancellation.sql`
- `20261126010000_active_transport_booking_guard.sql`
- `20261126020000_marketplace_order_rpc.sql`
- `20261126030000_marketplace_delivery_rpc.sql`
- `20261126040000_marketplace_in_person_rpc.sql`
- `20261126050000_marketplace_preserve_order_history.sql`

The carpool trip lifecycle migration was previously applied manually to live Supabase.

Verify its actual deployment status and migration history.

Do not blindly rerun historical migrations.

Do not execute a blanket `supabase db push`.

Resume unfinished Marketplace work if it remains incomplete, while checking dependencies on other modules.

Do not repeat completed work unnecessarily.

## 6. MANDATORY EXISTING SIMULATOR SCRIPTS

I already have separate driver and user simulator launch scripts.

You MUST inspect and prioritize:

- `./run_driver.sh`
- `./run_user.sh`

These scripts are expected inside:

`~/Developer/fyptest`

Before launching:

- Read the actual script contents.
- Verify simulator UUIDs.
- Verify Flutter launch arguments.
- Verify environment configuration.
- Verify Dart defines.
- Verify executable permissions.
- Verify GPS configuration.
- Verify simulator availability.
- Inspect additional existing driver, user, and GPS simulation scripts.

Launch the driver application in a dedicated terminal session:

```bash
cd ~/Developer/fyptest
./run_driver.sh
```

Launch the user application in a separate terminal session:

```bash
cd ~/Developer/fyptest
./run_user.sh
```

Keep both instances running simultaneously when practical.

Use existing scripts as the primary launch method.

Do not unnecessarily create replacement scripts, simulators, or development environments.

If a script fails:

- Inspect the actual error.
- Diagnose the root cause.
- Verify dependencies.
- Verify permissions.
- Verify simulator UUIDs.
- Repair the existing script where necessary.
- Retest the script.

If a script is missing or renamed, discover the actual equivalent.

Do not invent its contents.

Use alternative launch methods only when necessary and document the reason.

Do not expose sensitive Dart defines, API keys, passwords, tokens, or credentials.

## 7. MANDATORY DIRECT SIMULATOR TESTING

You must actively interact with the actual running application wherever available tools and permissions allow.

Use available simulator automation, accessibility, computer interaction, screenshot inspection, or UI testing capabilities.

Perform actual interactions:

- Tap buttons.
- Enter text.
- Fill forms.
- Navigate pages.
- Select locations.
- Create bookings.
- Accept bookings.
- Join and leave carpool rides.
- Create delivery requests.
- Create marketplace listings.
- Purchase marketplace items.
- Send and receive messages.
- Cancel transactions.
- Complete transactions.
- Verify overlays.
- Verify realtime status changes.
- Restart applications.
- Verify state recovery.

Inspect actual screenshots, application logs, and database records.

Do not consider a feature verified merely because:

- Source code appears correct.
- The application compiles.
- The application launches.
- Automated tests pass.
- A screenshot was captured.

Actual UI interaction is required wherever technically possible.

If direct interaction is unavailable, investigate alternative available automation capabilities.

Do not install major dependencies or request elevated permissions without approval.

Do not pretend to have performed simulator interactions that did not occur.

If manual assistance is genuinely necessary, batch the required actions and continue independent tasks.

## 8. MULTI-USER AND GPS TESTING

Use the existing user and driver simulators simultaneously.

Use authorized QA accounts or existing authorized quick-login functionality where appropriate.

Do not expose credentials or reset real user passwords without permission.

Verify both participant perspectives for:

- Solo transportation.
- Carpool.
- Delivery.
- Marketplace.
- Chat.
- Notifications.
- Realtime synchronization.
- Live location.

For marketplace testing, use appropriate buyer and seller accounts.

Inspect and reuse existing GPS simulation scripts.

Use existing location simulation tools, including `xcrun simctl location` where appropriate.

Test:

- Different user and driver locations.
- Nearby driver discovery.
- Driver movement.
- Pickup arrival.
- Destination arrival.
- Distance updates.
- Route updates.
- Location tracking.
- Stale location.
- Location unavailable.
- Location permission denied.

Do not create unnecessary new GPS infrastructure.

Verify actual database state against both simulator interfaces.

## 9. FUNCTIONAL TESTING SCOPE

The following modules are the minimum required scope.

Discover additional existing functionality from the actual codebase and include it in the QA tracker.

### MODULE 01 — Authentication, Registration & Profile

Test and fix:

- Registration.
- Login and logout.
- Empty and invalid input.
- Invalid credentials.
- Duplicate registration.
- Session persistence.
- Session expiration.
- Session recovery.
- Application restart.
- Password recovery.
- Profile viewing and editing.
- Profile image upload.
- Driver registration.
- Driver application status.
- Driver approval and rejection.
- Role-based navigation.
- Driver-only functionality.
- Account deletion.
- Related data handling.

Verify correct authentication and role-based behavior.

Use controlled testing for email-related functionality.

### MODULE 02 — Transportation: Solo / Private Ride

Test the complete lifecycle:

Request → Finding Driver → Accepted → In Progress → Completed.

Test and fix:

- Current location.
- Pickup selection.
- Destination selection.
- Location autocomplete.
- Route calculation.
- Distance calculation.
- Fare calculation.
- Driver availability.
- Booking creation.
- Driver discovery.
- Driver acceptance.
- Multiple drivers attempting to accept the same booking.
- Cancellation.
- Invalid cancellation.
- Duplicate booking prevention.
- Active booking restrictions.
- Live driver tracking.
- Passenger and driver chat.
- Payment-related states.
- Application restart during an active trip.
- Realtime synchronization.
- Trip completion.
- Booking history.

Preserve intended behavior:

- Replace the pre-booking interface with the active trip interface after booking.
- Prevent another transportation booking while an active trip exists.
- Apply this restriction across relevant transportation modes.
- Keep relevant active trip cards visible throughout the trip.
- Use the existing floating completion overlay.
- Do not introduce an unnecessary dedicated trip completion page.

Verify both frontend behavior and backend enforcement.

### MODULE 03 — Transportation: Carpool

Test and fix:

- Driver creates a ride.
- Destination selection.
- Departure date and time.
- Seat capacity.
- Fare calculation.
- Ride discovery.
- Instant joining.
- Passenger leaving.
- Seat availability.
- Full rides.
- Expired rides.
- Duplicate joining.
- Concurrent last-seat requests.
- Driver starts trip.
- Passenger status synchronization.
- Driver completes trip.
- Ride history.
- Chat.
- Live driver location.
- Cancellation restrictions.
- Payment-related restrictions.

Preserve intended business rules:

- Instant joining without driver approval.
- One seat per passenger booking.
- One destination per carpool ride.
- Per-seat fare based on offered capacity.
- No unexpected repricing when passengers join or leave.

Inspect existing approved cancellation rules before modifying them.

Do not invent new refund or cancellation policies.

Verify complete driver and passenger journeys.

### MODULE 04 — Delivery / Runner

Test all existing delivery categories, including food, essentials, parcel, and other requests.

Test the complete applicable lifecycle:

Request → Finding Runner → Accepted → Purchase Flow Where Required → In Progress → Completed.

Test and fix:

- Pickup and destination.
- Instructions.
- Distance.
- Delivery fare.
- Shopping budget.
- Runner acceptance.
- Duplicate acceptance prevention.
- Actual purchase cost.
- Receipt upload.
- Additional cost approval.
- Purchase rejection.
- Cancellation.
- Valid status transitions.
- Invalid status transitions.
- Live location.
- Chat.
- Payment.
- Delivery history.
- Network interruption.
- Application restart.

Verify parcel delivery does not incorrectly require shopping steps.

Verify food and essentials follow the intended purchase, receipt, and approval workflow.

Verify both user and runner interfaces.

### MODULE 05 — Marketplace

Resume unfinished Marketplace work based on the latest implementation.

Test and fix:

- Create listing.
- Edit listing.
- Delete listing.
- Mark as sold.
- Browse listings.
- Search and filtering.
- Category selection.
- Image upload and display.
- Wishlist.
- Seller information.
- Chat with Seller.
- Buy Now.
- Meetup purchases.
- Cash on Delivery purchases.
- Purchases with delivery.
- Buyer and seller order history.
- Buyer and seller synchronization.
- Sold listings.
- Unavailable listings.
- Price changes during checkout.
- Duplicate checkout.
- Concurrent checkout.
- Failed checkout.
- Interrupted checkout.
- Existing order recovery.

Verify Marketplace and Delivery integration.

Ensure:

- Users cannot purchase their own listings.
- Unavailable listings cannot incorrectly be purchased.
- Duplicate requests do not create duplicate orders.
- Existing conversations are preserved where intended.
- Marketplace delivery creates the correct linked order and delivery request.
- Partial failures do not leave orphan records.
- Order totals are correct.
- COD fees are correct.
- Delivery fees are correct.
- Payment amounts match confirmed transactions.
- Order history remains consistent.
- Listing deletion does not unintentionally destroy important historical records.
- Account deletion and admin operations remain compatible with history protection.

Complete outstanding concurrency and authenticated-role tests if still missing.

Do not introduce new inventory reservation policies without understanding existing requirements.

### MODULE 06 — Payment Synchronization

Inspect the actual payment architecture across:

- Solo transportation.
- Carpool.
- Delivery.
- Marketplace.

Test and fix:

- Payment initiation.
- Correct booking or order reference.
- Correct payment amount.
- Pending payment.
- Successful payment.
- Failed payment.
- Cancelled payment.
- Interrupted payment.
- Returning to the application after payment.
- Application closed during payment.
- Duplicate payment initiation.
- Repeated callbacks.
- Incorrect references.
- Incorrect amounts.
- Payment status synchronization.
- Booking status synchronization.
- Marketplace and linked delivery synchronization.
- Payment history.
- Earnings eligibility.

Ensure the same transaction cannot create duplicate payment effects.

Verify basic callback authenticity and transaction integrity.

Use mocked responses, isolated testing, or a verified payment sandbox.

Do not initiate real financial transactions.

Do not invent refund, settlement, commission, or payout policies.

Document genuine payment provider limitations and continue independent work.

### MODULE 07 — Driver Earnings & Withdrawals

Test and fix:

- Earnings visibility for eligible drivers.
- Role-based access.
- Solo transportation earnings.
- Carpool earnings.
- Delivery earnings.
- Earnings calculation.
- Completed transaction eligibility.
- Paid transaction eligibility.
- Duplicate earnings prevention.
- Available balance.
- Withdrawal request.
- Insufficient balance.
- Duplicate withdrawal requests.
- Pending withdrawal.
- Approved withdrawal.
- Rejected withdrawal.
- Completed withdrawal.
- Admin synchronization.
- Earnings history.
- Withdrawal history.

Verify unpaid, cancelled, and incomplete transactions do not incorrectly contribute to available earnings.

Verify withdrawal amounts cannot exceed the available balance.

Use synthetic financial records.

Never initiate real payouts.

### MODULE 08 — Chat, Inbox & Notifications

Test and fix:

- Solo transportation chat.
- Carpool chat.
- Delivery chat.
- Marketplace chat.
- Conversation creation.
- Correct conversation participants.
- Text messages.
- Image messages.
- Message ordering.
- Realtime delivery.
- Inbox ordering.
- Unread indicators.
- Notification navigation.
- Duplicate conversations.
- Empty and invalid messages.
- Failed message recovery.
- Application restart.
- Deleted or unavailable related records.

Verify actual message sending and receiving using both simulators.

Do not verify only the sender's perspective.

Avoid unsolicited real emails or notifications.

### MODULE 09 — Live Location, Maps & SOS

Test and fix:

- Location permissions.
- Disabled location services.
- Current location.
- Location autocomplete.
- Nearby suggestions.
- Map initialization.
- Route rendering.
- Route changes.
- Driver location broadcasting.
- Passenger location updates.
- Stale location.
- GPS unavailable.
- Network unavailable.
- Active trip tracking.
- Application backgrounding.
- Application resuming.
- SOS creation.
- SOS visibility in admin.
- SOS status synchronization.

Reuse existing GPS scripts.

Use controlled synthetic SOS records.

Do not trigger real emergency calls or external emergency responses.

### MODULE 10 — Laravel Admin Panel

Run the existing Laravel admin application using its current Laravel Herd configuration.

Verify the actual local application URL.

Use available browser interaction tools to test the actual admin interface.

Test and fix:

- Admin login and logout.
- Dashboard.
- User management.
- Driver applications.
- Driver approval and rejection.
- Transportation bookings.
- Carpool rides.
- Delivery requests.
- Marketplace listings.
- Marketplace orders.
- SOS alerts.
- Withdrawal requests.
- Search.
- Filtering.
- Pagination.
- Record details.
- Status updates.
- Empty states.
- Invalid records.
- Error handling.

Verify mobile-to-admin synchronization.

Verify admin-to-mobile synchronization.

Ensure admin actions do not create invalid application states or unintentionally destroy important historical data.

Use isolated databases or controlled synthetic records for write operations.

### MODULE 11 — Cross-Module Integration

Test and fix interactions between:

- Authentication and role changes.
- Driver approval and driver functionality.
- Transportation and driver availability.
- Solo and carpool booking restrictions.
- Marketplace and delivery.
- Payment and booking status.
- Payment and earnings.
- Earnings and withdrawals.
- Chat and booking lifecycle.
- SOS and admin.
- Notifications and navigation.
- Account deletion and historical records.
- Application restart and unfinished transactions.
- Multiple users acting simultaneously.

Do not treat modules as independent systems.

Verify that fixing one module does not break another.

### MODULE 12 — UI/UX Consistency

Preserve the existing KHIDMA design language.

Do not unnecessarily redesign the application.

Test and fix:

- Loading states.
- Success overlays.
- Error overlays.
- Warning overlays.
- Confirmation dialogs.
- Existing AppOverlay implementation.
- Disabled button states.
- Duplicate tap prevention.
- Empty states.
- Retry actions.
- Keyboard overflow.
- Layout overflow.
- Navigation.
- Back button behavior.
- Safe areas.
- Status indicators.
- Realtime UI refresh.
- Broken image handling.
- Long text handling.
- Inconsistent widgets.

All user-facing application strings must be in English.

Use existing standardized UI components where appropriate.

### MODULE 13 — Stability, Performance & Cleanup

Identify and fix:

- Unnecessary API requests.
- Duplicate realtime subscriptions.
- Uncancelled timers.
- Uncancelled streams.
- Stale asynchronous responses.
- Race conditions.
- Invalid null handling.
- Widget lifecycle issues.
- State updates after disposal.
- Excessive rebuilding.
- Loading states that never finish.
- Unhandled exceptions.
- Runtime crashes.
- Broken imports.
- Relevant analyzer warnings.
- Unnecessary debug logging.
- Memory and resource leaks.

Avoid unrelated large refactors.

Do not remove working functionality merely to reduce code size or analyzer warnings.

## 10. MANDATORY BUG, ERROR AND LOOPHOLE FIXING

For every module, actively attempt to break the intended workflow.

Do not only test successful scenarios.

Investigate:

- Rapid repeated button presses.
- Duplicate requests.
- Two users performing conflicting actions.
- Multiple drivers accepting the same request.
- Concurrent last-seat requests.
- Duplicate marketplace checkout.
- Repeating completed actions.
- Skipping required steps.
- Invalid status transitions.
- Returning to outdated screens.
- Stale prices.
- Cancelling during an ongoing operation.
- Network interruption during writes.
- Application restart during transactions.
- Delayed realtime updates.
- Duplicate realtime events.
- Repeated payment callbacks.
- Partial database writes.
- Incorrect ownership.
- Incorrect role access.
- Invalid numeric values.
- Negative amounts.
- Invalid coordinates.
- Missing related records.
- Deleted records.
- Expired records.
- Incorrect balances.
- Inconsistent UI and database states.
- Unexpected navigation.
- Application crashes.
- Unhandled exceptions.

This list is not exhaustive.

Discover additional bugs and loopholes independently.

Every reproducible functional bug discovered within the authorized scope must be investigated and fixed.

Do not merely add discovered bugs to a report and move on.

For every discovered issue:

1. Reproduce it.
2. Identify the root cause.
3. Determine affected modules.
4. Implement the smallest reliable fix.
5. Add regression coverage where practical.
6. Rebuild or restart as required.
7. Repeat the actual failing interaction.
8. Verify that the fix works.
9. Verify no related regression.
10. Commit the verified fix.

A disabled button alone is not sufficient protection against duplicate database operations.

Use appropriate atomic transactions, database constraints, conditional updates, and concurrency controls.

Do not suppress errors, weaken assertions, remove functionality, or bypass required workflow steps merely to make tests pass.

Do not silently change established business rules.

Ask me only when an important business decision cannot be determined from existing evidence.

## 11. SECURITY SCOPE

Advanced security hardening is deferred.

Address basic safeguards that affect functional correctness:

- Authentication.
- Ownership validation.
- Role validation.
- Input validation.
- Basic authorization.
- Valid status transitions.
- Duplicate operation prevention.
- Transaction integrity.
- Basic payment callback authenticity.
- Safe credential handling.
- Prevention of obvious unauthorized modification.

Do not weaken existing security controls.

Defer extensive penetration testing, advanced threat modelling, comprehensive infrastructure hardening, and enterprise security redesign.

Maintain a separate deferred security findings document.

If a serious issue could cause financial loss, credential exposure, unauthorized modification, or destructive data changes, flag and contain the risk immediately.

Do not expose an unsafe flow to real users or real financial transactions.

## 12. DATABASE TESTING AND MIGRATION SAFETY

Inspect the existing local PostgreSQL environment before creating another one.

Previously used configuration:

- PostgreSQL 17
- Data directory: `/private/tmp/khidma-07b-pg-data`
- Socket directory: `/private/tmp/khidma-07b-pg-socket`
- Port: `55437`
- TCP listening disabled
- Disposable QA databases

Verify that this environment still exists and is safe.

Reuse existing SQL fixtures and concurrency scripts.

Test:

- Database constraints.
- RPC functions.
- Atomic transactions.
- Transaction rollback.
- Duplicate prevention.
- Concurrent requests.
- Authenticated-role behavior.
- Ownership restrictions.
- Status transitions.
- Related record consistency.
- Migration compatibility.

Use disposable local databases for destructive and concurrency testing.

Never run destructive fixtures against live Supabase.

For controlled live integration testing:

- Verify the target environment.
- Use authorized synthetic QA accounts and records.
- Avoid modifying unrelated records.
- Record created QA identifiers.
- Prevent uncontrolled external side effects.
- Do not expose sensitive user information.

Obtain explicit approval before:

- Applying live database migrations.
- Deploying Edge Functions.
- Destructive database operations.
- Real financial transactions.
- Real payouts.
- Changes to refund, commission, settlement, or other financial policies.

Do not blindly execute `supabase db push`.

Prepare exact migrations, preflight checks, verification queries, expected effects, and recovery procedures.

Batch deployment approval requests where safe and appropriate.

Continue independent tasks while waiting for approval.

## 13. AUTOMATED TESTING

Use appropriate testing levels:

- Dart unit tests.
- Flutter widget tests.
- Flutter service tests.
- Mock HTTP tests.
- Flutter integration tests.
- PostgreSQL transaction tests.
- PostgreSQL concurrency tests.
- Authenticated-role tests.
- Laravel feature tests.
- Laravel integration tests.
- Actual iOS simulator tests.
- Multi-user end-to-end tests.
- Cross-module regression tests.

Inspect existing test infrastructure.

Add regression tests for discovered bugs.

Run relevant commands:

```bash
flutter analyze
flutter test
```

For Laravel, verify database isolation and test configuration before running:

```bash
php artisan test
```

Perform actual iOS builds when required.

Do not execute commands blindly.

Do not fabricate test results.

Clearly distinguish source inspection, mocked tests, isolated database tests, actual simulator tests, multi-user tests, and live integration verification.

## 14. AUTONOMOUS EXECUTION

For every module:

1. Inspect existing implementation.
2. Understand intended functionality.
3. Map the complete user journey.
4. Review existing fixes and tests.
5. Test actual simulator behavior.
6. Discover bugs and loopholes.
7. Reproduce issues.
8. Identify root causes.
9. Implement fixes.
10. Add regression tests.
11. Run relevant automated tests.
12. Hot reload, hot restart, or rebuild.
13. Retest actual simulator interactions.
14. Verify database consistency.
15. Verify both participant perspectives.
16. Verify cross-module behavior.
17. Review code changes.
18. Commit verified changes.
19. Update persistent checkpoints.
20. Continue automatically.

Do not stop after each minor fix.

Do not stop after completing a single module.

Do not repeatedly ask whether you should continue.

Do not repeatedly ask me to run commands you can execute yourself.

Do not ask me to manually operate simulators if you have the necessary interaction capabilities.

Do not repeatedly ask me to pull, rebuild, restart, or test when you have local access.

Use your available terminal, Git, simulator, browser, and development capabilities directly.

Batch necessary questions and manual actions.

If one task is blocked, continue other independent tasks.

Only pause when a genuine blocker, required approval, unavailable capability, or enforced system limit prevents further authorized progress.

## 15. GIT AND CHANGE MANAGEMENT

Work safely with both repositories.

- Preserve existing uncommitted work.
- Verify branches before editing.
- Continue on the existing audit branch if appropriate.
- Avoid unnecessary branches.
- Avoid unrelated changes.
- Review diffs before committing.
- Create meaningful commits for coherent fixes.
- Do not force push.
- Do not merge into main without approval.
- Do not delete branches without approval.
- Do not overwrite unrelated work.
- Do not commit credentials.
- Do not commit sensitive configuration.
- Do not commit unnecessary generated files.
- Do not silently change production configuration.

Use local commits to preserve verified progress.

Push only to the appropriate development branch when authorized.

Never claim a commit or push succeeded unless it actually succeeded.

## 16. PERSISTENT PROJECT MEMORY

This is a long-running task that may exceed a single context window or session.

The project must remain recoverable across context compaction, session interruption, usage limits, model changes, and future Codex sessions.

Before substantial implementation begins, save the complete task requirements in:

`docs/qa/MASTER_TASK.md`

Maintain the following persistent files:

- `docs/qa/MASTER_PROGRESS.md`
- `docs/qa/CURRENT_TASK.md`
- `docs/qa/TEST_RESULTS.md`
- `docs/qa/BUG_REGISTER.md`
- `docs/qa/PENDING_TASKS.md`
- `docs/qa/HANDOVER.md`
- `docs/qa/MIGRATION_STATUS.md`
- `docs/qa/DEFERRED_SECURITY.md`

Reuse equivalent existing documentation instead of creating unnecessary duplicates.

If equivalent files already exist, document their actual paths in HANDOVER.md.

These files are the persistent source of truth for continuing the project.

Do not rely exclusively on conversational context.

## 17. MANDATORY CHECKPOINT UPDATES

Update persistent checkpoints:

- Before starting a major task.
- After discovering a significant bug.
- After implementing a fix.
- After running important tests.
- After creating a commit.
- After completing a module.
- Before switching modules.
- Before context compaction or session termination whenever possible.

Do not wait until the end of the session to document progress.

Every checkpoint must record:

- Current module.
- Current task.
- Current branch in both repositories.
- Latest commit in both repositories.
- Relevant modified files.
- Completed work.
- Uncommitted changes.
- Actual test results.
- Failed tests.
- Unresolved bugs.
- Database migration status.
- Simulator status.
- Running processes.
- Synthetic QA record identifiers where appropriate.
- Pending approvals.
- Exact next action.
- Remaining tasks in priority order.

Do not store credentials or sensitive configuration values.

Preserve recoverable work even when a session ends unexpectedly.

## 18. CONTEXT AND TOKEN MANAGEMENT

Manage context efficiently.

- Avoid repeatedly reading entire repositories.
- Read targeted files and relevant code sections.
- Avoid unnecessarily large terminal outputs.
- Summarize completed work into persistent documentation.
- Reuse verified findings.
- Reuse existing test evidence.
- Avoid repeating completed tests unless regression verification is necessary.
- Store large logs and screenshots outside conversational context where appropriate.
- Use context compaction when supported.
- Keep conversational progress updates concise.
- Prioritize implementation and testing over lengthy explanations.

Do not deliberately reduce necessary testing quality merely to save tokens.

If context or execution capacity becomes limited, finish the current safe operation where possible, preserve progress, and update the handover.

Do not perform unsafe deployments merely to finish before a limit.

## 19. SESSION RECOVERY

If execution is interrupted, the next session must:

1. Read MASTER_TASK.md.
2. Read HANDOVER.md.
3. Read MASTER_PROGRESS.md.
4. Read CURRENT_TASK.md.
5. Read PENDING_TASKS.md.
6. Read relevant test and migration records.
7. Verify Git state in both repositories.
8. Inspect uncommitted changes.
9. Verify simulator and local service availability.
10. Resume the exact unfinished task.
11. Continue through the remaining modules.

Do not restart the entire audit.

Do not repeat completed implementation unnecessarily.

Do not discard existing work.

Do not mark unfinished work as complete.

A session ending does not mean the project is complete.

## 20. QA TRACKING AND EVIDENCE

Maintain a functional test matrix.

For every test case, record:

- Test ID.
- Module.
- Feature.
- User role.
- Preconditions.
- Test steps.
- Expected result.
- Actual result.
- Testing environment.
- Evidence.
- Status.
- Related bug.
- Related fix.
- Commit reference.

Use statuses:

- NOT STARTED
- IN PROGRESS
- FAILED
- IMPLEMENTED — NOT VERIFIED
- AUTOMATED TESTS PASSED
- SIMULATOR TESTS PASSED
- INTEGRATION TESTS PASSED
- BLOCKED
- VERIFIED COMPLETE

Maintain a bug register containing:

- Bug ID.
- Severity.
- Reproduction steps.
- Root cause.
- Affected modules.
- Fix.
- Regression coverage.
- Retest result.
- Commit reference.

Progress percentages must reflect actual verified completion and a defined test scope.

Do not invent completion percentages based on code volume.

Store evidence appropriately without exposing credentials, sensitive personal data, or unnecessary large files.

## 21. DEFINITION OF DONE

A module is complete only when:

- Intended functionality is implemented.
- Complete user journeys work.
- Relevant roles can perform intended actions.
- Invalid actions are rejected.
- Important edge cases are tested.
- Database records remain consistent.
- Status transitions are correct.
- Realtime synchronization works where required.
- UI feedback is clear.
- Relevant automated tests pass.
- Actual simulator tests pass where applicable.
- Multi-user tests pass where applicable.
- Cross-module regressions are checked.
- No known blocking functional bugs remain.
- Remaining limitations are explicitly documented.

Do not mark a module VERIFIED COMPLETE merely because the code compiles or mocked tests pass.

If an external dependency prevents verification, mark the affected functionality as BLOCKED or partially verified.

Do not claim that the application is completely bug-free or production-ready without sufficient evidence.

## 22. FINAL REGRESSION

After completing the modules, perform consolidated regression testing.

Verify:

- Fresh application launch.
- Existing session recovery.
- Normal user functionality.
- Driver functionality.
- Admin functionality.
- Solo transportation lifecycle.
- Carpool lifecycle.
- Delivery lifecycle.
- Marketplace lifecycle.
- Safe payment testing.
- Earnings.
- Withdrawals.
- Chat.
- Notifications.
- Live location.
- Controlled SOS testing.
- Application restart during active transactions.
- Cross-module synchronization.
- Database constraints.
- All existing and newly added automated tests.

Use the existing driver and user simulator scripts.

Resolve discovered regressions before declaring functional completion.

## 23. FINAL DELIVERABLES

Provide:

1. Module-by-module completion status.
2. Functional test matrix.
3. Automated test results.
4. Actual simulator test results.
5. Multi-user integration results.
6. Database transaction and concurrency results.
7. Bugs discovered and fixed.
8. Business logic loopholes discovered and resolved.
9. Major files changed.
10. Commit references.
11. Migration and deployment status.
12. Remaining limitations.
13. Remaining manual verification requirements.
14. Deferred security findings.
15. Final FYP demonstration readiness assessment.
16. Instructions for running both applications.

Be transparent about what has and has not been verified.

## 24. START EXECUTION NOW

Begin immediately.

First:

- Inspect both local repositories.
- Fetch and inspect the latest GitHub updates.
- Reconcile the historical checkpoint with the actual latest implementation.
- Inspect existing QA documentation.
- Save this master task into persistent project documentation.
- Establish persistent checkpoint files.
- Inspect `./run_driver.sh`.
- Inspect `./run_user.sh`.
- Inspect existing GPS scripts.
- Verify the simulator environment.
- Establish the current testing baseline.

Resume unfinished Marketplace work if still incomplete.

Then systematically complete all remaining modules while performing regression checks on previously completed functionality.

Use the existing driver and user simulators for actual end-to-end testing.

Use the existing Laravel admin environment for actual browser testing.

Discover and fix bugs, errors, incomplete functionality, and business logic loopholes independently.

Do not merely produce a plan.

Do not stop after identifying issues.

Do not stop after individual fixes or modules.

Do not wait for routine confirmation.

Continue autonomously while authorized work and execution capacity remain.

If interrupted, preserve the exact continuation state.

The objective is a stable, complete, reliable, and demonstrable KHIDMA application with all intended functionality working correctly.

Advanced security hardening will be handled separately.

START NOW.