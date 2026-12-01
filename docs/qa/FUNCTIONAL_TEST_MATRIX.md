# Functional test matrix

## Scoped acceptance addendum — 2026-12-01

The four post-closure acceptance cases, test levels, direct screenshots, hosted read-only results, and outstanding simulator/Edge verification are recorded in `MANUAL_ACCEPTANCE_2026-12-01.md`. This addendum supersedes no Phase 3 historical result. Do not mark the new carpool/meetup UI journeys as direct passes until simulator interaction succeeds; do not mark hosted meetup payment rejection as a pass until the single-function deployment is separately approved and probed safely.

## Final bounded matrix — 2026-11-30

The authoritative Phase 3 journey table, hosted record identifiers, evidence level, and limitations are in `FINAL_REPORT.md`. Direct simulator/hosted passes: solo, carpool, parcel delivery, Marketplace listing/meetup order, two-way seller/buyer chat and inbox, moving driver marker/ETA, controlled SOS/admin, and over-balance form rejection. Automated/isolated passes: Flutter 93, Laravel 51/426, Marketplace quote/four races, withdrawal sequential/concurrent, current-source iOS build. Hosted negative payment probes passed (401/405/409). Valid signed callback success/replay and fresh registration/driver approval are not marked as runtime passes. Historical rows below are retained for traceability and superseded where they say deployment was pending.

Current-session matrix; historical scenario evidence remains in the existing QA reports.

| Test ID | Module/feature | Role | Preconditions/steps | Expected | Actual | Environment/evidence | Status | Bug/fix/commit |
|---|---|---|---|---|---|---|---|---|
| BASE-01 | Flutter suite | QA | Run flutter test | All pass | SDK cache denied | Local /private/tmp/khidma-flutter-test.log | BLOCKED | — |
| BASE-02 | Dual simulators | user/driver | Inventory then original launch scripts | Both running | Inventory denied | Local simctl | BLOCKED | — |
| ADMIN-BASE | Admin regression | all test roles | SQLite memory; php artisan test | Suite passes | 42 tests/368 assertions pass | /private/tmp/khidma-admin-test.log | AUTOMATED TESTS PASSED | baseline 334d365 |
| AUTH-UI-01 | Empty login | anonymous | Tap Login empty | Reject | Required fields message | iPhone 17 integrated installed revision unknown; CUA AX | SIMULATOR TESTS PASSED | none |
| AUTH-UI-02 | QA login | User 1 | Existing quick login | Home | Home shown | Same installed build | SIMULATOR TESTS PASSED | none |
| MKT-UI-01 | Search/reset | User 1 | No-match term; Reset search | Empty then restored | As expected | Same installed build, CUA AX | SIMULATOR TESTS PASSED | none |
| MKT-UI-02 | Listing validation | User 1 | Sell; Post listing empty | Reject | Valid name/price message | Same installed build | SIMULATOR TESTS PASSED | none |
| MKT-QUOTE | Delivery quote | buyer | New Dart/SQL tests | Reject stale price/incorrect fee | Not executed | Runtime permission blocked | IMPLEMENTED — NOT VERIFIED | MKT-QUOTE-01/02 |
| ADM-MKT | Listing create/COD edit/history deletion | admin | Synthetic SQLite, 4 HTTP tests | Valid CRUD; preserve history | 4 pass | MarketplaceManagementTest | AUTOMATED TESTS PASSED | ADM-MKT-01/02/03; uncommitted |
| ADM-WD | Withdrawal terminal/replay guards | admin | Synthetic SQLite, 3 HTTP tests | Pending only; immutable final state | 3 pass | WithdrawalTransitionTest | AUTOMATED TESTS PASSED | ADM-WD-01; uncommitted |

## Module status (current-session scope)

| Module | Status / remaining evidence |
|---|---|
| 01 Authentication/Profile | Installed-build login smoke passed; full lifecycle pending |
| 02 Solo | Historical coverage only; current multi-user regression pending |
| 03 Carpool | Historical coverage only; current concurrency/GPS regression pending |
| 04 Delivery | Source inspected; current complete lifecycle pending |
| 05 Marketplace | Installed-build search/validation passed; local quote/recovery unverified; concurrency prepared |
| 06 Payments | Source-confirmed callback integrity blocker; isolated provider suite pending |
| 07 Earnings/Withdrawals | Admin conditional transition regression passes; eligibility/balance/atomic mobile withdrawal pending |
| 08 Chat/Notifications | Two-participant verification pending |
| 09 Location/Maps/SOS | GPS launch configuration inspected; actual scenarios pending |
| 10 Admin | 49 automated tests pass; browser/service access blocked |
| 11 Cross-module | Not verified; no full journey claimed |

## 2026-11-29 continuation evidence

| MOBILE-REGRESSION | Full Flutter suite | all | `flutter test` | No test failures | 86 passed | Local elevated Flutter run | PASS |
| PAY-CALLBACK-CONTRACT | ToyyibPay callback integrity | provider callback | Source contract assertions | POST/hash/unpaid/state guards present | Contract test passed; Edge serve blocked by missing Docker/Podman | Local source only; no deployment | PASS — runtime pending |
| CASH-PAY-AUTH | Transport/delivery/Marketplace cash confirmation | driver/seller | Authenticated owner + lifecycle filters | Unauthorized, stale, and delivery-online orders rejected | Regression tests passed | Local MockClient | PASS |
| NOTIFICATION-AUTH | Notification mutation ownership | authenticated user | Mark/read/delete own notification | Query includes authenticated owner | Regression test passed | Local MockClient | PASS |
| PAYMENT-AMOUNT | Transport/carpool/provider amount integrity | buyer/rider | Reload server fare/seat data; reject mismatched bill amount | Cached/stale amount cannot reach bill creation | 89-suite + contract tests pass | Local MockClient/source contract | PASS — Edge runtime pending |
| WITHDRAWAL-BALANCE | Withdrawal available-balance validation | driver | Re-read earnings and claimed totals before insert | Over-balance request rejected | Regression + 90-suite pass | Local MockClient; atomic RPC absent | PASS — atomic concurrency pending |
| ACCOUNT-DELETE-SESSION | Delete-account session cleanup | authenticated user | Successful function response | Local auth session cleared | Synthetic regression + 91-suite pass | Local MockClient; no live deletion | PASS |
| CARPOOL-CASH-AUTH | Carpool cash confirmation ownership | rider | Authenticated rider + unpaid accepted/completed booking | Unauthorized/stale updates rejected | Regression + 92-suite pass | Local MockClient | PASS |

## Closure disposition — 2026-11-30

The matrix is frozen. Remaining rows requiring backend approval/runtime or controlled two-user data are listed in `CLOSURE_TASKS.md`; no additional exploratory scenarios are being added.

| REALTIME-UI-01 | Realtime channel error lifecycle | user/driver | Current-source dual simulator hot restart | No unhandled channel exception; UI remains usable | Both simulators hot-restarted after listener guards; clean logs; 92-test suite passes | Local iOS simulators | PASS |
