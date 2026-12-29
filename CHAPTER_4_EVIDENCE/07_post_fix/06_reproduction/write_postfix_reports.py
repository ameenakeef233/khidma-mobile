from pathlib import Path
import json,datetime
R=Path(__file__).resolve().parents[1];O=R/'05_reports';s=json.loads((O/'test_statistics.json').read_text())
text=f'''# KHIDMA Chapter 4 - post-fix technical testing report

Generated {s['generated_utc']}. This report supersedes the pre-fix assessment for the **local working copy only**. All evidence paths below are relative to `CHAPTER_4_EVIDENCE/07_post_fix`. Original evidence is preserved in `../00_baseline/PRE_FIX_EVIDENCE.zip` and the earlier raw folders.

## Outcome and release boundary

The confirmed profile exposure, client role escalation, legacy table grants and unwired Maps protections are fixed and verified locally. Payment creation and callback settlement now use stored server quotes, bill bindings, authoritative provider transaction lookup and atomic, replay-safe settlement. The provider responses in these tests are fixtures. This does not establish successful live or hosted sandbox payment execution.

**No production migration, deployment, business-data modification, real payment, emergency call, commit or push occurred.** Both repositories remain on local branch `fix/chapter4-security`. Mobile base: `{s['mobile_base']}`. Admin base: `{s['admin_base']}`. The admin application required no source change; its existing permission and approval paths were retested against the fixed local schema. The reviewable patch and final source hashes are in `00_scope/remediation.patch` and `00_scope/source_state.json`.

Full release acceptance remains pending the deployment and external-provider checks listed below. The application is not described as production-secured by these local results.

## 4.1 / 4.2 - environment, scope and controls

The current Flutter application, Laravel panel and original Supabase public/private schema were assessed together. A fresh PostgreSQL 17.11 copy of the original schema and ACLs was used, followed by the three new migrations. The cluster accepts only a private Unix socket, with `listen_addresses=''`; PostgREST and test web servers bind to loopback. All actors, orders, receipts, ledger entries, reports and admin users are fictitious. SQL suites use transactions or separate disposable databases. PHPUnit uses SQLite memory, array mail and isolated test configuration.

The local Auth helpers, session adapter and Storage metadata fixture are test infrastructure. They are not a hosted Auth/Storage/Realtime engine and are not deployment migrations. Native GPS samples came from OS-level iOS Simulator location injection through actual Geolocator, DriverLocationBroadcaster, DriverStatusService and REST/SQL. No independent physical reference measurements exist.

The supplied Chapter 4 document and original 106-ID structure form remain unchanged in `../00_scope`. The chapter's separate 145-case UAT document was not supplied. No human UAT sign-off, UEQ study or MobSF result is claimed.

## 4.3.1-4.3.3 - architecture, database and access protection

`20270104000000_profile_access_boundaries.sql` enables profile RLS, removes anonymous access and limits private-row reads to the owner. The authenticated `profile_directory` projection exposes identity fields only; email and GPS are excluded. The mobile profile/name/member/handover queries use that projection. The actual PostgREST foreign-key relationships to the projection were verified, preserving names in existing service and handover interfaces.

Client column privileges and an additional trigger reject role, account email and identity changes. New profiles are created by `ensure_student_profile`, using the authenticated Auth identity and student role, ignoring forged role metadata. Driver applications allow vehicle/contact edits but prohibit applicant approval. Driver deactivation can only demote the caller. The trusted Laravel approval path still works and was verified through a real local admin action followed by a mobile REST read.

Driver coordinates are available through the participant-scoped `driver_location` RPC. Tests cover the driver, assigned private-ride passenger, accepted carpool passenger, delivery customer, linked marketplace buyer/seller and unrelated users. Access ends when the service completes. The mobile tracking service uses this RPC with the existing shared invalidation/polling mechanism. The ten legacy public tables are retained, with RLS enabled and client grants removed. Both global and schema-specific future-function default grants are revoked; future tables/functions require explicit client access.

A clean-chain security run caught surviving schema-specific function grants after the initial global-default correction. The migration now removes both. `02_tests/clean_migration_chain_v2.log` and `02_tests/final_security_sql_v2.log` record the successful clean application and expanded permission tests. These are functional authorization checks, not a penetration-test certification.

## 4.3.3 - actual Google Maps entry points

Both `google-location/index.ts` and `compute-route/index.ts` now invoke their guarded handlers through `withSupabase({{ auth: "user" }})`. Actual entry-point tests run under Deno 2.9.10 and the real Supabase server wrapper, with ephemeral local JWT signing material and strict fetch fixtures. Anonymous, app-key-only, invalid and expired tokens are rejected before SQL/provider work. Verified requests charge the actor's SQL budget; quota denial, limiter outages, methods and malformed bodies fail closed. Provider-format contracts are retained.

There are **19 actual Maps entry-point tests**, plus the existing handler and quote checks. Google responses are fixtures; hosted deployment, Cloud Console key restrictions, real provider quota settings and real Google routing are not verified by this run. Native map tiles may render, but fixture route failures must not be interpreted as a production routing failure or a successful road-route test.

## 4.3.5 - payment integrity and unchanged business rules

`20270105000000_bound_payment_settlement.sql` adds private payment intents and server-only RPCs. A reserved intent binds the authenticated payer, service reference, provider environment and authoritative amount in cents. Bill creation reuses a ready intent, rejects a concurrent preparation and saves the provider bill before returning its URL. Quotes are rechecked under locks. No fabricated payer email or provider error body is logged.

The callback accepts bounded POST data, rejects duplicate form fields and conflicting status/reference aliases, and validates the documented provider hash with constant-time comparison. Only the signed callback status drives success handling. A successful callback must match an existing stored bill/reference/environment/amount and a paid transaction returned by the owner-authenticated ToyyibPay lookup. The canonical provider invoice is used for idempotency. Settlement locks the business rows and intent, rejects invoice reuse and commits payment/ledger/listing updates atomically. A changed or cancelled order enters `review_required`, without silently marking it paid.

The real current handlers were also exercised through local PostgREST and the fixed SQL schema for Private Ride, Delivery, Carpool and Marketplace. **Eight simultaneous first callbacks per service**, followed by a replay, all left one ledger entry per source. Delivery's RM3 fee and RM5 goods reimbursement were asserted separately in that fixture. The four-service scenarios and an unbound-bill rejection produced **5/5 passed integration scenarios**. No provider bill, checkout or bank settlement was performed.

Existing business rules remain: Meetup is chat-only; Delivery checkout snapshots item price plus fixed shipping; the seller chooses KHIDMA or self-shipping after payment. Inside/Outside minimum delivery fees remain RM3/RM5, without an additional work fee. Price, ownership, pickup, driver-mode, cash, seat-capacity, cancellation and handover assertions are retained.

Provider protocol references used for defensive implementation: [ToyyibPay API reference](https://toyyibpay.com/apireference/) and [Supabase server usage examples](https://supabase.com/docs/reference/server/usage-examples). A future approved sandbox test must confirm the provider's actual payload/amount/invoice conventions and failure behavior.

## 4.4.2 - actual automated and integration results

| Layer | Actual final result | Evidence / scope |
|---|---|---|
| Flutter Analyzer | 0 errors; 0 warnings; 192 information findings; exit 1 | `02_tests/flutter_analysis_final`; default informational lint failure remains explicit |
| Flutter tests | 593 passed; 1 existing skipped; 0 failed | `02_tests/flutter_tests`; exact case inventory in `05_reports/flutter_cases.json` |
| Laravel tests | 86 passed: 85 Feature + 1 Unit; 670 assertions | `02_tests/laravel_tests`; isolated database and mail |
| Node server tests | 27 passed | `02_tests/node_tests` |
| Deno tests | 54 passed; 0 failed | `02_tests/deno_tests_final`; real wrapper, fixture providers |
| Python tests | 7 passed | `02_tests/python_tests`; repository guard and fake-process wireless supervisor |
| SQL suites | 34/34 passed | `02_tests/sql_suites_postfix`; 23 fixed-schema suites, 11 historical migration fixtures |
| Concurrency suites | 10/10 passed | `02_tests/concurrency_complete`; fixture type retained per suite |
| Actual REST security checks | 20/20 passed | `02_tests/rest_security_final`; anonymous, owner, unrelated, approval, GPS and view relationships |
| Payment handler + REST + SQL | 5/5 passed | `02_tests/payment_first_callbacks`; provider responses are fixtures |
| Native service integration | 10/10 passed | `02_tests/native_events.jsonl`; current application services and real local REST/SQL |
| Native UI actions, latest canonical outcomes | 14 passed | `05_reports/native_UI_latest.json`; prior failed harness attempts retained |
| Admin browser checks | 24/24 passed | `02_tests/admin_*_results.json`; permission, CRUD, approval and shared-data checks |
| Native screen rendering | 40/41 expected headers found | One listing-detail recovery state; screen rendering is not workflow acceptance |
| Additional native safe actions | Group create passed; SOS cancel passed | Real form creation with two members; no emergency action or SOS record |

The concurrency suites cover active private/carpool booking exclusion, carpool capacity, checkout/chat idempotency, withdrawals, community, handovers, reputation, API budgets and seller dispatch. Current native service tests additionally cover competing acceptance, pickup stages, completion, cash/ledger integrity, food budget approval, quotes, owner/mode validation and chat without following.

Unused private widgets and never-supplied constructor parameters were removed or narrowed. Existing rendered layouts were preserved. The 192 informational style findings remain outside this critical/high remediation; default analysis still returns exit 1. The sole existing Flutter skip has no supplied skip reason and is not counted as passed.

## Failed attempts, fixture maintenance and unresolved native states

All original and intermediate logs are retained. Updated listing fixtures supply required condition/location/method data. Checkout fixtures now use the current checkout and post-payment seller choice. Private-ride fixtures follow heading → picked up → destination stages. Client online-payment forgery remains denied; trusted fixture payment writes are clearly marked. Direct Storage metadata deletion is asserted as denied. Chat tests now reflect chat-anyone and mutual-follow direct group membership. Legacy connection attention expectations were updated to the implemented contract.

Test-only helper grants are explicit under the hardened defaults. Concurrency runs use fresh owned fixtures, avoiding stale database state and obsolete checkout signatures. Numeric fees are compared numerically. Delivery reimbursement is asserted separately from earned fee. No production trigger, RLS policy or business guard was disabled to make a current security test pass.

The retained group photo test identified a real preview defect. `20270106000000_conversation_photo_preview.sql` preserves the correct Photo label for an uncaptained group photo. The original assertion now passes.

Initial native composer and handover retries failed because the harness did not wait for the enabled send frame and selected an older offer. Corrected tests retain the send/assignment assertions and pass with the exact offer. Early REST GPS tests assumed assignments that admin/handover tests had legitimately changed; final checks use the actual assigned and unrelated synthetic actors. Payment harness attempts with a wrong local URL, reused synthetic bill codes and an incorrect combined-fee ledger expectation are retained separately; no financial rule was relaxed.

One native listing-detail screen still renders its recovery state when the local Realtime transport is absent. Some carpool stream-dependent paths have the same infrastructure limit. These are the existing medium-priority availability findings, not proof that production Realtime is down. No full native success is claimed for those paths.

## 4.4.3 - acceptance and traceability

`05_reports/CHAPTER_4_CASE_MATRIX.csv` maps all **106 unique supplied form IDs** to chapter sections, baseline observations and conservative post-fix technical outcomes. Unexecuted exact form scenarios remain NT; external-provider scenarios remain blocked even when related lower-layer tests pass. The former SEC-02/DB-07 profile failures now have direct local permission proof. This matrix is not the missing 145-case document and is not human UAT. No aggregate percentage combines unit tests, SQL suites, screen headers and human acceptance cases.

## 4.4.5 - GPS delivery, accuracy and tracking

Three changed simulator coordinates reached local PostgreSQL after **1.117 s, 1.118 s and 14.364 s** in this run. These are observed OS-injection-to-database delivery intervals, with roughly one-second polling resolution and existing broadcaster timing. They are not physical location error measurements or a latency distribution.

A fourth, new coordinate reached the actual assigned passenger's native DriverStatusService observer in **4.094 s**. This used the participant-scoped RPC and shared 15-second polling fallback. The raw native event and timestamps are in `02_tests/gps_receiver_result.json`. This is not Supabase Realtime transport validation and does not establish visual marker animation. Unauthorized and completed-service location access was separately denied in SQL and REST checks.

Physical GPS accuracy at the library, faculty and cafeteria is **BLOCKED** because the user confirmed no independent reference measurements. No mean error, RMSE, CEP, metre tolerance or accuracy pass rate is reported. Road-route correctness and independent distance accuracy are also unverified in this isolated provider-fixture run.

## 4.4.6 - remaining blockers and next approval boundary

1. Production is unchanged. The local migrations and Edge/mobile changes require a coordinated, separately approved deployment and staging verification. Existing clients reading other private profile rows need the matching app update. Confirm the migration role can manage the intended default privileges before deployment.
2. Bills created before payment-intent binding have no safe inferred mapping. Inventory/reconcile outstanding bills before rollout. Unbound callbacks fail closed; review/refund handling for changed or cancelled paid orders needs an approved operational plan. No existing production bill was inspected, backfilled or modified.
3. Hosted Google OAuth/linking, token refresh/logout, binary Storage, SMTP/Gmail delivery, real Maps restrictions/provider routing, hosted Realtime and ToyyibPay sandbox lifecycle remain unverified here. These require isolated connected environments and any required approval.
4. Physical reference measurements, the separate 145-case UAT document, human sign-off, UEQ and MobSF evidence remain unavailable. Current informational analyzer findings and medium/low UX issues are listed separately in `DISCOVERED_ISSUES.md`.

## Deliverables and reproducibility

The 46-figure index follows the supplied Chapter 4 numbering. Every figure retains its scope and partial/blocked caption. Architecture, full/core/focused ERDs and the payment sequence describe the actual local implementation. Generated technical evidence views are explicitly labelled; they are not impersonated Terminal or Supabase screenshots. Original application/admin captures are not retouched.

Use `README.md`, the raw execution metadata/logs, versioned SQL/concurrency attempts, exact source hashes, the editable diagram sources and the reproduction notes together. The baseline archive and final file manifest preserve the audit trail. Only the three reviewed migration files are application changes; do not deploy the exported local schema or Auth fixtures.
'''
(O/'TESTING_REPORT.md').write_text(text)
(O/'DISCOVERED_ISSUES.md').write_text('''# KHIDMA discovered issues - post-fix status

Scope: local uncommitted branch `fix/chapter4-security`. Production, GitHub and hosted functions were not changed. See TESTING_REPORT.md for actual counts and limitations; all paths below refer to the post-fix evidence pack.

| ID / original priority | Local status | Verification and remaining boundary |
|---|---|---|
| C4-SEC-01 / Critical | Fixed locally | Own-row profile RLS; safe identity projection; constrained bootstrap and demotion; protected role/email/status/GPS. Clean-chain SQL + 20 REST checks; actual Laravel approval still works. Not deployed. |
| C4-SEC-02 / High | Fixed locally | Ten legacy tables retain data but have RLS and no client grants. Future table/function access is explicit; both schema-specific and global defaults tested. Not deployed. |
| C4-SEC-03 / High | Fixed locally | Actual Maps entry points now use verified-user handlers. 19 Deno wrapper tests prove auth, budget and validation locally. Hosted entry points/key restrictions remain unverified and unchanged. |
| C4-PAY-01 / High assurance gap | Local implementation and integrity tests complete; provider acceptance blocked | Stored payer/quote/bill/environment binding, authenticated callback, authoritative provider lookup, unique canonical invoice and transactional settlement. Four services withstand eight simultaneous first callbacks each with one ledger credit. Provider responses are fixtures; real sandbox handshake/refund/reconciliation not executed. |
| C4-QA-01 / test maintenance | Fixed for confirmed failures; informational lint debt remains | 34/34 SQL and 10/10 concurrency suites pass. Analyzer errors/warnings 0/0, information findings 192; default exit 1. One existing Flutter skip remains. |
| C4-UX-01 / Medium | Partially addressed where needed for privacy; otherwise open | GPS uses scoped RPC with polling and native receiver proof. Listing detail and some carpool streams still require Realtime; isolated no-Realtime screen run has 1/41 header failure. No claim production Realtime is down. |
| C4-UX-02 / Low | Open, outside security scope | Existing Malay handover/SOS copy and stale private-share instructions remain. No unrelated UI/copy redesign was applied. |
| C4-DOC-01 / evidence limits | Updated technical pack; external evidence blocked | New diagrams, report, actual results and 106-case mapping delivered. Original chapter has older revision/fulfilment descriptions. Missing 145-case UAT, human sign-off, UEQ, MobSF and independent GPS references remain explicit. |
| C4-UX-03 / newly confirmed during retest | Fixed locally | Uncaptained group photos used the wrong conversation preview. Narrow migration fixes the label; original photo assertion passes. |

Deployment blockers: use a coordinated mobile/Edge/database rollout after approval; verify the migration role's authority; reconcile pre-existing unbound bills rather than guessing their ownership/amount; establish review/refund handling for changed or cancelled paid orders. No production data was inspected or modified for these steps.

Intermediate failures remain in the raw attempt logs: old fixtures/signatures, clean-chain default permissions, exact-card UI selection, composer frame timing, changed synthetic GPS assignments and reused synthetic bill codes. Final results distinguish those corrected harness/fixture issues from the remaining unavailable provider paths. No security or business guard was weakened to obtain a pass.
''')
(R/'README.md').write_text('''# KHIDMA Chapter 4 - latest local post-fix evidence

Start with [the report](05_reports/TESTING_REPORT.md), [PDF](05_reports/TESTING_REPORT.pdf), [issues](05_reports/DISCOVERED_ISSUES.md), [statistics](05_reports/test_statistics.json) and [figure atlas](05_reports/FIGURE_ATLAS.pdf).

Changes are local and uncommitted on `fix/chapter4-security`. Nothing was deployed, pushed or applied to production. External providers are fixtures except ordinary native map-tile rendering. No real payments, emails, payouts or emergency actions occurred.

The original report and captures are preserved in the parent baseline archive and earlier raw folders. Exact source hashes and a reviewable patch are under `00_scope`; editable diagrams are under `04_diagrams`; all test attempts are under `02_tests`. The exported schema is local evidence, not a deployment script. Reproduction notes explain the isolated infrastructure and missing providers.
''')
print('Wrote post-fix report and separate issue register.')
