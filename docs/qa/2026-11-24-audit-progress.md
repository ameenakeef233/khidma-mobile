# KHIDMA audit — execution checkpoint

Status: IN PROGRESS, not production sign-off. Both repositories are on
`codex/khidma-quality-audit`. No commit, push, merge, schema change or payment
logic change has been made by this audit. Existing admin edits are preserved.

## Executed evidence

| ID | Mode | Scenario | Expected / actual | Result |
|---|---|---|---|---|
| AUTH-01 | iOS simulator, live test account | Empty login | Required-field error, remains on login | Pass |
| AUTH-02 | iOS simulator, live API | Invalid credentials | Rejected, no navigation | Pass |
| AUTH-03 | iOS simulator | Empty registration and short password | Required-field and six-character errors | Pass |
| AUTH-04 | iOS simulator + widget regression | Register with software keyboard | Previously overflowed by 58 px; scrollable layout now shows no overflow | Fixed; native scroll gesture still unverified due automation error |
| AUTH-05 | Widget regression | Login/Register at 390×844, 340 px keyboard, 1.3 text scale | No overflow; submit reachable and validation works | Pass |
| AUTH-06 | iOS simulator | Test User 1 and Driver 1 login/logout | Successful navigation and logout confirmation | Pass |
| AUTH-07 | iOS simulator | User 2 quick-login fixture | Invalid credentials | Failed fixture; no password reset attempted |
| RIDE-01 | iOS simulator, Google APIs | UiTM Segamat → Billion Segamat autocomplete/routing | Both places found, route displayed, 13.3 km, fare RM18.95 | Pass |
| RIDE-02 | iOS simulator, shared test backend | Create synthetic booking | Finding-driver UI replaces form; Home shows same active trip | Pass |
| RIDE-03 | iOS simulator, sequential accounts | Driver accepts, starts, completes synthetic trip | Accepted → in_progress → completed, success overlays; active card clears | Pass |
| CHAT-01 | iOS simulator, test backend | Send synthetic transport message | Message appears in conversation | Pass; recipient realtime concurrency not verified |
| CAR-01 | iOS simulator | Discover available carpool rides | Past September ride still displayed in November | Fail, P2; not fixed |
| CAR-02 | iOS simulator | Open Post Ride without locations | Submit disabled, automatic fare placeholder | Pass |
| DEL-01 | iOS simulator | Food vs parcel category | Budget shown for shopping, absent for parcel; instructions change | Pass |
| DEL-02 | iOS simulator | Delivery without endpoints | Request button disabled | Pass |
| MKT-01 | iOS simulator | Browse marketplace | Listing cards, prices and sold labels load | Pass |
| MKT-02 | iOS simulator | No-match search then Reset search | Empty state then restored listings | Pass |
| UNIT-01 | Flutter unit tests | Solo/carpool fare minimum, distance, rounding and seat division | Existing formulas match deterministic values | Pass |
| UNIT-02 | Flutter unit tests | Delivery minimum, assistance fee and category handling | Existing formulas match deterministic values | Pass |
| API-01 | Mock HTTP + real AuthService | Invalid auth response | Converted to AuthServiceException; no profile write | Pass |
| API-02 | Mock HTTP + real services | Anonymous role/driver acceptance | Student fallback; accept blocked before HTTP call | Pass |
| API-03 | Mock HTTP + real BookingService | Cancel receives zero updated rows | Failure reported; ID and allowed-state filters sent | Pass |

Manual tests used iPhone 17 Pro, iOS 26.5, app bundle `com.akiff.Khidma`.
There are two installed apps named Fyptest: select the recently updated app.
A second iPhone 17 simulator was observed; it was not used for this regression.
The native automation scroll API returned `noWindowsAvailable`; this is a tool
limitation, not evidence that app scrolling is broken.

## Automated baseline and latest results

- Baseline Flutter starter counter test failed (Supabase not initialized and
  obsolete counter assertions). Replaced with actual auth validation/layout tests.
- Latest Flutter suite: **12 tests pass**. HTTP mocked; no real emails/payments.
- Debug iOS simulator build succeeds. Google Maps plugin reports an existing
  Swift Package Manager support warning.
- Baseline and final checkpoint analyzer: 48 warnings/info, zero errors.
  No new diagnostics; final suite rerun passes all 12 tests. `git diff --check` passes.
- Laravel baseline: **25 tests, 61 assertions pass**, isolated SQLite memory DB.
  These are Breeze/profile/example tests, not coverage of admin business modules.
- PHP baseline syntax check: 56 files passed.

## Changes in this checkpoint

- `lib/pages/loginpage.dart` and `registerpage.dart`: LayoutBuilder + scrolling
  content with minimum height retain centered appearance on tall screens and
  allow overflow content to scroll when keyboard/text scaling reduces space.
- `test/widget_test.dart`: required-field, short-password and responsive layout
  regression tests, isolated Supabase initialization.
- `test/auth_service_test.dart`: mock HTTP auth and booking transition guards.
- `test/fare_service_test.dart`: deterministic tests of existing price rules.

## Priority findings still unresolved

1. **P0: payment callback authenticity/replay** — source review of
   `supabase/functions/toyyibpay-callback/index.ts` found payment success accepted from callback payload
   without verified provider authenticity; replay may reset linked delivery.
   Reproduce with isolated mocked provider/database only. Proposed fix: verify
   provider status against stored reference, amount, currency and payer; perform
   atomic idempotent transition; never move a completed delivery backwards.
   Requires specific payment-logic approval from master prompt before edits.
2. **P0: database authorization** — read-only live metadata showed `profiles`
   RLS disabled and broad public table grants. Some booking policies allow broad
   own-row updates, exposing role/payment/status fields. Proposed fix: inventory
   active vs legacy tables, narrow grants, enforce field/role transitions via
   server operations, verify with anonymous/student/driver/admin matrix in an
   isolated database. Requires reviewed migration/rollback and RLS approval.
3. **P0: admin authorization** — `admin/routes/web.php` protects management
   routes with auth only; public Laravel registration exists. Authentication
   alone does not establish administrator permission. Prepare deny-by-default
   admin access policy and test every management route before deployment.
4. **P1: admin marketplace create** — controller uses `Str::uuid()` without
   importing `Illuminate\Support\Str`; new-listing path needs regression test
   and scoped fix while preserving user's original edits.
5. **P1: registration role trust** — mobile registration can request role 2
   directly; driver approval workflow can be bypassed unless backend enforces it.
6. **P1: missing transactional protections** — marketplace order create is
   select-then-insert; withdrawal balance checks are not atomic. Confirm with
   isolated concurrency tests; no load against shared third-party services.
7. **P2: stale carpool discovery** — open rides are filtered by status only in
   `lib/services/carpool_service.dart:48`; expired departures remain visible.
8. **P2: session restore** — app starts at LoginPage; restoration/navigation needs
   restart and token-expiry testing, including active-trip recovery.
9. **P2: admin route** — users.edit exists but UserController has no edit method.
10. **P2: English UI requirement** — mixed Malay/English labels remain in active
    trip, home, profile and marketplace; polish after behavior/security coverage.
11. **Security exposure: quick-login credentials** — testing shortcuts currently
    appear in all builds; remove credentials from release artifact and rotate
    shared test credentials before distribution (never log their values).

## Remaining work (not executed; do not label pass)

- Complete carpool post/join/leave, last-seat concurrency and cancellation tests.
- Full delivery create/accept/purchase approval/receipt/complete/chat lifecycle.
- Marketplace create/edit/upload/ownership/order/delivery/wishlist lifecycle.
- Recipient-side chat realtime, long input, duplicates and network interruption.
- Registration success/duplicate account, password reset, refresh/expiry,
  account deletion using isolated fixtures (no real email or deletion yet).
- Admin browser E2E, CRUD/status propagation, authorization, CSRF/XSS/IDOR tests.
- Mocked Edge Function payment/auth/error/replay suite and isolated load tests.
- SOS mocked tests only: do not call the real `tel:999` action.
- Android emulator/real devices, accessibility, offline and memory/profile runs.
- Full cross-system consistency matrix, final regression and diff review.
- Update both AGENTS.md files LAST, as user requested, once audit work is done.

Tooling: Deno, Docker, psql, k6/Locust and project Playwright were not available
in baseline checks. Do not claim these suites were run. No dependencies added.

Resume from this checkpoint rather than rerunning the completed transport trip.
The synthetic trip was completed unpaid and its QA chat message remains in test
data; no payment or payout was initiated. No test records were deleted.
