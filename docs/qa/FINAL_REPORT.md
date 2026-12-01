# KHIDMA Phase 3 final verification report

## Post-closure manual acceptance addendum — 2026-12-01

The user reported four new acceptance issues after this Phase 3 report. Their scoped implementation, direct evidence, and outstanding verification are in `MANUAL_ACCEPTANCE_2026-12-01.md`. The prior Phase 3 closure statements below are historical and do not certify the newly changed screens or the staged meetup payment Edge guard. The acceptance batch is not a hosted deployment; `create-payment` needs separate approval before its new meetup rule is live.

Date: 2026-11-30. Scope: the frozen FYP core journey matrix. Phase 1 and Phase 2 were completed at their documented stopping points; this report records the bounded Phase 3 evidence. Existing unrelated hosted records were preserved. No real payment, payout, emergency call, or new hosted deployment was performed in Phase 3.

## Result and readiness

The independently executable core demonstration is **ready with one explicit payment limitation**. No reproducible P0/P1 defect remains in the journeys exercised below. A valid signed ToyyibPay success callback and repeated-success idempotency were **not runtime verified**: `TOYYIBPAY_SECRET_KEY` is available to the deployed function but not to isolated QA tooling. Do not claim that a real online payment completed in the FYP demonstration. A safe positive callback test needs the deployment owner to provide a temporary isolated signing fixture or an approved way to sign a callback for a dedicated QA payment record, without disclosing the production secret or touching genuine financial records. The absence of a local Deno/Docker/Podman Edge runtime also prevents an isolated function replay test here.

## Hosted backend and repositories

- Supabase project `hxrhegbxpigijevoxydj`: the eight approved migrations were deployed and verified in order. The previously compatible instant-join and carpool lifecycle migrations were not replayed. `create-payment` v19 and `toyyibpay-callback` v32 were deployed; `delete-account` v7 was unchanged. Hosted object, grants, trigger, constraint, and record-count checks are in `DEPLOYMENT_PACKAGE.md` and `MIGRATION_STATUS.md`.
- A private public-schema/data logical backup was checksummed and restored into isolated PostgreSQL 17 before deployment. It is not a whole-project Auth/Storage/PITR snapshot. See `DEPLOYMENT_PACKAGE.md` for location, scope, and recovery limits.
- Final mobile commit: `fdb8d66` before this report; final documentation commit is recorded in `HANDOVER.md`. Admin functional fix: `999e746` (Marketplace order display and SOS queue). Both repositories were fetched and compared with their remote tracking branches on 2026-11-30; no remote updates appeared. Neither branch was pushed or merged.

## Final functional matrix

| Core journey | Direct evidence and result | Limit |
|---|---|---|
| Authentication/profile | Existing QA user and driver sessions loaded the current-source app on separate simulators; role, profile, inbox, activity, and earnings surfaces showed the corresponding account. Registration required-field/short-password and auth/session behaviors have Flutter tests. | Fresh registration, email verification, and expired-token recovery were not rerun against hosted QA accounts. |
| Driver application/admin approval | Existing approved `driver1` role and active state were visible in the driver simulator; admin application/role management has Laravel coverage. | A new hosted approval was not performed because it can send an external email and would change an additional account. The existing driver-registration role-trust concern remains deferred in `DEFERRED_SECURITY.md`; review before distribution. |
| Solo transport | User1 requested a dedicated QA ride, driver1 accepted from Driver Hub, started and completed it. Hosted booking `afb6fb9e-0863-4cc0-b124-f4571a88958e` was completed/unpaid with RM27.48 fare. A second dedicated ride for live GPS verification, `267fcb8a-5d78-4c8c-b67c-2b85f624fcf6`, was also completed/unpaid at RM27.32. | No fare was paid. |
| Carpool | Driver1 posted a synthetic ride, user1 joined one seat, driver started and completed. Both screens showed completed/unpaid; hosted ride `09fbfc42-c239-44d8-b521-5940afe7e5ee` and booking `de2057c2-c5a1-4e19-9e18-097900b7c836` matched; two of three seats remained. | No fare was paid. |
| Delivery | User1 submitted a synthetic parcel, driver1 accepted, started, and completed it. User simulator updated to “Delivery completed.” Hosted request `9ec7a657-6ac5-46df-b9da-f6909a516d0e` was completed/unpaid with RM12.20 fee and assigned driver. | No physical pickup or payment. |
| Marketplace | Driver1 posted listing `6d1e61f9-cd50-4923-8ff6-9752641adb73`; buyer saw it, exchanged two-way chat, and confirmed a meetup order. Hosted order `eec9ced4-8d68-4f93-965b-55c36803bc7b` was pending/unpaid at RM1.00. Admin browser displayed correct buyer, seller, product, and amount after fix. | Online delivery checkout and provider bill were not executed because real bills/payments are excluded. RPC quote and races passed in isolated PostgreSQL. |
| Payment synchronization | Hosted anonymous payment rejected 401; authenticated amount mismatch rejected 409 before bill creation; callback GET rejected 405 and invalid signature rejected 401. Client/server contract tests passed. | Signed success, linked-delivery success mutation, and replay under concurrent valid callbacks remain unverified runtime evidence. |
| Earnings/withdrawal | Driver profile displayed RM232.76 available; a synthetic RM1,000 form request was rejected and hosted query found zero new driver1 withdrawal rows. Protected RPC and direct-write grants were verified after deployment. Isolated sequential and concurrent overdraw tests passed. | No real withdrawal, approval, payout, or bank account was used. The UI error was generic (“Incomplete information”); this is P2 copy. |
| Chat/inbox | Buyer and seller sent two synthetic Marketplace messages; both participants’ chat and the seller inbox showed the conversation. | Broader transport/delivery chat variants were not repeated. |
| Live location/map | During dedicated active solo booking, passenger saw a live driver marker and 3.4 km/7 min estimate. Driver simulator GPS changed from latitude 2.5100 to 2.4990; hosted driver profile updated to 2.499/102.863 and passenger view changed to 0.4 km/1 min without restarting. | Simulator GPS only; no physical travel. |
| SOS/admin | Controlled authenticated `qa_simulation` alert `c22d56f2-0a3d-4996-9de9-cf9fab035a48` appeared in authenticated Laravel admin and was resolved there; hosted status/timestamp matched, and three pre-existing alerts stayed pending. | No emergency dialer or external notification was triggered. |
| Admin/cross-module | Actual authenticated Laravel browser showed hosted dashboard, Marketplace order, and SOS queue. P1 blank-order/blank-SOS display defects were fixed, regression-tested, browser-retested, and committed in `999e746`. | The local browser server stopped after the authenticated session; its earlier direct evidence and tests remain valid. |

## Final regression evidence

| Check | Final result |
|---|---|
| `flutter test` | 93 passed; `/private/tmp/khidma-phase3-flutter-test.log` |
| `flutter analyze` | 0 errors; 70 existing warning/info diagnostics; `/private/tmp/khidma-phase3-analyze.log` |
| `php artisan test` | 51 passed, 426 assertions; `/private/tmp/khidma-phase3-admin-test.log` |
| Isolated PostgreSQL 17 | Marketplace sequential/quote assertions, four authenticated checkout races, withdrawal sequential assertions, and concurrent overdraw serialization passed. TCP listening disabled. Databases: `khidma_07b_disposable_market_phase3_1796042210` and `khidma_07b_disposable_market_withdraw_phase3_1796042210`. |
| Current-source iOS build | `flutter build ios --simulator --no-codesign` succeeded; `build/ios/iphonesimulator/Runner.app`. |
| Original simulator scripts | `./run_driver.sh` and `./run_user.sh` built/launched the current source in separate iPhone 17 and iPhone 17 Pro sessions. Both remained booted after final build. |
| Git integrity | Both tracking branches fetched; no upstream change; `git diff --check` passed. Final commit/worktree state is in `HANDOVER.md`. |

## Known non-blocking limits and external requirement

- The valid signed payment success/replay case is the only remaining external Phase 3 verification dependency. It cannot be inferred from source tests or negative hosted probes. It needs an isolated QA signing fixture and dedicated record; the current task does not authorize a real bill/payment or exposing the signing secret.
- Existing analyzer deprecations/style diagnostics (70) are P2. Withdrawal over-balance copy is generic. Additional UI polish and broad exploratory cases are outside the frozen scope.
- Fresh account registration/email recovery and a new driver approval were not hosted runtime-tested in this bounded run. Automated validation and existing approved account/admin evidence are separate from that claim.
- Advanced security hardening, including historical role trust and release quick-login concerns, remains deferred. Reconcile it before distributing beyond the FYP test environment.

## FYP demonstration checklist

1. Use the dedicated QA Supabase project `hxrhegbxpigijevoxydj` and the current mobile/admin branches; retain the existing backup and do not reset data.
2. Launch `./run_driver.sh` on iPhone 17 and `./run_user.sh` on iPhone 17 Pro; confirm `driver1` is active and `user1` is signed in. Use the GPS scripts for the Segamat simulation.
3. Demonstrate a synthetic solo request, driver accept/start/complete, and the passenger live marker/ETA update; leave payment unpaid.
4. Demonstrate a synthetic carpool post/join/start/complete and a parcel request/runner accept/start/complete; label each as QA with no physical service.
5. Demonstrate seller listing, buyer chat/inbox, and meetup purchase; do not open a provider bill or pay.
6. Show the admin dashboard, Marketplace order details, driver application/withdrawal management, and controlled QA SOS row. Do not trigger the emergency dialer, notification, or payout.
7. Explain the deployed payment guards using the recorded 401/405/409 probes; describe signed success/replay as unverified until the isolated signing fixture is supplied.

**Stopping point:** independently executable Phase 3 checks are complete. Preserve the synthetic QA records and stop functional development. Do not present online payment success as verified.
