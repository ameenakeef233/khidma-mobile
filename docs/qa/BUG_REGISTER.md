# Bug register — 2026-11-29

## Manual acceptance findings — 2026-12-01

| ID | Priority | Root cause | Local disposition | Verification gap |
|---|---|---|---|---|
| ACCEPT-CARPOOL-01 | P1 | Driver discovery rendered own unfiltered stream | Shared eligibility filter plus dedicated owned Active/History management | Simulator tap check pending window access |
| ACCEPT-HOME-01 | P1 | Home only subscribed to active solo transport | Delivery and accepted carpool backend streams render shared cards | Delivery screenshot/hosted state observed; carpool UI transition pending |
| ACCEPT-MEETUP-01 | P1 | Generic purchase copy and no server deal-method exclusion | Direct payment copy/client guard; Edge guard staged | Separate `create-payment` deployment and hosted negative probe required |
| ACCEPT-LAYOUT-01 | P1 | Non-flexible monetary Row children overflow narrow constraints | Adaptive amount and related header layouts | Narrow widget regression passed; exact original screenshot unavailable |

Detailed evidence: `MANUAL_ACCEPTANCE_2026-12-01.md`.

## Final Phase 3 disposition — 2026-11-30

Previously recorded Marketplace, callback, withdrawal, realtime, and admin P0/P1 code fixes are committed and their applicable automated/isolated/hosted rejection tests passed. Admin blank-order and blank-SOS P1 display defects were browser-reproduced, fixed, regression-tested, browser-retested, and committed as `999e746`. No new reproducible P0/P1 defect was found in the bounded two-user simulator journeys. The valid signed success/replay callback is an external verification gap, not a passed test. Generic over-balance form copy is P2. See `FINAL_REPORT.md` for the final matrix and explicit limits; older statuses below are historical.

| ID | Severity | Reproduction / evidence | Root cause | Affected | Fix / test | Status |
|---|---|---|---|---|---|---|
| MKT-QUOTE-01 | P1 | SQL accepts p_fare=0 for 5km; current Dart formula is 4.50 | RPC trusts caller fee | Marketplace/delivery/payment | New quote migration and SQL fixture; Dart contract test | IMPLEMENTED — NOT VERIFIED |
| MKT-QUOTE-02 | P1 | Seller changes price while buyer selects destination; RPC stores new price but UI pays old listing price | Missing expected-price comparison | Marketplace/payment | Expected price argument and atomic guard | IMPLEMENTED — NOT VERIFIED |
| MKT-RECOVERY-01 | P1 | After create succeeds, payment link failure leaves linked request; retry RPC rejects existing request, history reopens listing | No resumable checkout path | Marketplace/delivery | Pending | Source-confirmed; runtime reproduction pending |
| PAY-01 | P0 | Callback uses submitted success/ref directly and resets linked delivery to finding_driver | No provider verification or atomic replay guard | All paid services | Isolated payment work pending; do not use real payments | Source-confirmed; not deployed fix |

No fix committed or simulator-retested yet. Prior bug IDs/results remain in historical QA reports.

| ADM-MKT-01 | P1 | POST valid listing returns 500, isolated HTTP test | Missing Str import | Admin marketplace | Import + create regression | AUTOMATED TESTS PASSED |
| ADM-MKT-02 | P2 | PUT COD listing fails validation | COD omitted from admin methods | Admin/mobile marketplace | Validation + selector + edit regression | AUTOMATED TESTS PASSED |
| ADM-MKT-03 | P1 | DELETE history-protected listing returns 500 | FK violation not handled | Admin/order history | Scoped FK error handling + rendered redirect regression | AUTOMATED TESTS PASSED |

| ADM-WD-01 | P1 | Process twice changes timestamp; process/reject terminal status rewrites history | Unconditional updates | Admin withdrawals | Pending-only atomic conditional update, 3 regression tests | AUTOMATED TESTS PASSED |

MKT-RECOVERY-01 now partially implemented in listing/service; remains IMPLEMENTED — NOT VERIFIED and incomplete for unavailable listings/provider idempotency.

## 2026-11-29 continuation updates

- `PAY-01`: callback hash validation, POST-only handling, unpaid/state guards, and Marketplace delivery transition guard implemented. Source contract test passes; live Edge runtime remains unverified because local Docker/Podman is unavailable. No deployment.
- New functional guards fixed: transport/delivery cash payment could be written without driver/lifecycle ownership; Marketplace seller could mark delivery orders paid; notification mutations were not owner-scoped. Regression tests now cover each guard.
- Payment amount integrity follow-up: transport/carpool reused cached fare values and `create-payment` trusted client amounts. Both now reload/validate caller-scoped server rows; contract and client tests pass. Edge runtime/deployment remains unperformed.
- Earnings: withdrawal service could trust a stale UI balance. It now rechecks current earned/claimed totals before insert; over-balance regression passes. Atomic multi-request prevention still requires a missing schema/RPC.
- Account lifecycle: delete-account returned to Login while retaining the deleted client session. The service now signs out after successful deletion; synthetic regression passes.
- Carpool payment: direct `markBookingAsPaid` lacked rider/state filters. Guarded to the authenticated rider's unpaid accepted/completed booking; regression passes.
- Payment function context: server-side amount validation now requires a user JWT/RLS-scoped context rather than relying on anonymous access; contract test passes.

## Closure disposition — 2026-11-30

Known P0/P1 source defects are fixed and committed. Remaining entries marked runtime/deployment-pending are external verification dependencies, not claims of completion. The finite disposition and stopping condition are recorded in `CLOSURE_TASKS.md` and `DEPLOYMENT_PACKAGE.md`.

## Realtime listener disposition — 2026-11-30

| REALTIME-UI-01 | P1 | Current-source dual simulator hot restart emitted unhandled `RealtimeSubscribeException(channelError)` from direct listeners | Direct subscriptions lacked `onError` handlers | Notifications/offers, driver availability, activity snackbars | Added fail-closed handlers; dual hot restart and observation clean; 92-test suite passes | FIXED — COMMITTED IN CLOSURE BATCH |

## Phase 2 backend disposition — 2026-11-30

| WITHDRAWAL-RACE-01 | P0 | Two concurrent client balance checks could both insert withdrawals against one available balance | No protected hosted operation; direct table insert was allowed to authenticated roles | Earnings/withdrawals | Added `request_withdrawal` profile-row lock, authoritative earnings calculation, direct-write revocation, Flutter RPC client, and isolated concurrency regression | IMPLEMENTED LOCALLY — PENDING APPROVED DEPLOYMENT |
| BACKEND-RECON-01 | P1 | Hosted project had no migration history and stale payment/callback functions | Manual SQL deployments were not represented in local history; hosted functions predated current guards | Backend integration | Object-level reconciliation and executable package updated; no live writes | PACKAGE READY — PENDING APPROVAL |
