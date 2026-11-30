# Pending tasks

## Final disposition — 2026-11-30

No further independently executable Phase 3 task remains. The only external verification dependency is a valid signed synthetic ToyyibPay callback with replay against a dedicated QA record, requiring a safe isolated signer for `TOYYIBPAY_SECRET_KEY`. Do not disclose a production secret, create a real payment bill, or replay against genuine financial records. P2 analyzer/copy items and advanced security hardening are deferred. See `FINAL_REPORT.md`; historical lists below are superseded.

All 11 modules in MASTER_TASK.md remain subject to its definition of done.
1. Obtain permitted local runtime access; fetch both repositories, run baseline and original simulator scripts.
2. Marketplace concurrency/authenticated roles, pricing, stale checkout, interrupted recovery, history compatibility.
3. Payment callback verification/idempotency with isolated mocks; no real payments.
4. Delivery lifecycle, earnings/withdrawals with synthetic financial records.
5. Authentication/profile/account deletion and transport/carpool regression.
6. Two-party chat/realtime/location, controlled SOS, admin browser integration.
7. Consolidated regression, reviewed local commits, deployment approval package where needed.

## Updated continuation checkpoint

Completed in this batch: 86-test mobile regression, current-source dual simulator rebuild, cash-payment ownership/lifecycle guards, Marketplace seller payment-method guard, notification owner scoping, and ToyyibPay callback source protections. Remaining: local Edge runtime test after Docker/Podman availability, two-party delivery/chat/location UI verification, atomic earnings/withdrawal balance policy where schema exists, and final consolidated matrix. No live deployment or financial transaction is authorized.

Payment amount validation is now also covered for transport/carpool and the server-side `create-payment` function. Current full suite is 89 passing; fresh local PostgreSQL quote/concurrency fixtures pass. Remaining modules are unchanged and still require direct evidence.

Withdrawal balance is now rechecked client-side before insertion; full suite is 90 passing. Do not mark atomic concurrent balance enforcement complete until a scoped local schema/RPC or approved hosted test target exists.

Account deletion session cleanup is now covered; full suite is 91 passing. Direct live account deletion remains intentionally unperformed.

Carpool cash-payment ownership is now covered; full suite is 92 passing. Remaining modules still require direct two-party and cross-module evidence.

Payment function caller-auth context is now explicit. Remaining Edge runtime verification still depends on local Docker/Podman and no live deployment is authorized.

## Frozen closure list — 2026-11-30

See `docs/qa/CLOSURE_TASKS.md` for the finite P0/P1/P2 list and `docs/qa/DEPLOYMENT_PACKAGE.md` for the one consolidated backend review package. Do not add new scope.

## Final runtime checkpoint — 2026-11-30

The simulator-discovered realtime P1 is fixed: direct notification/offer, driver availability, and activity listeners now consume transient channel errors. Both current-source simulator sessions hot-restarted cleanly after the patch. Final mobile suite is 92 passing; analyzer has zero errors (70 warnings/info); simulator build succeeded. Remaining tasks are only the frozen external backend/two-user evidence items.
