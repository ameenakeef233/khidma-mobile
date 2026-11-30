# KHIDMA final closure task list

## Final disposition — 2026-11-30

The approved backend rollout and all independently executable bounded Phase 3 checks are complete. `FINAL_REPORT.md` records the final matrix and demonstration checklist. One external test dependency remains: valid signed synthetic ToyyibPay success/replay with an isolated signer for `TOYYIBPAY_SECRET_KEY`; it was not claimed as passed. No further audit or functional expansion is planned. The predeployment P0/P1 lists below are historical.

Updated 2026-11-30. This is the finite remaining list for the functional-completion phase.

Deployment update 2026-11-30: the owner classified hosted active/pending rows as preserved QA fixtures. Eight approved pending migrations and two payment Edge Functions deployed successfully; the earlier P0 deployment blockers below are resolved by hosted object checks and safe rejection probes. Full signed success callback and two-user write journeys remain unverified P1 evidence gaps, not passed tests. The current checkpoint is `HANDOVER.md`.

## P0 — external blockers requiring one controlled deployment/review

1. **Hosted backend rollout and verification.** The Marketplace quote RPC, lifecycle RPCs, callback integrity changes, and caller-authenticated payment validation are committed locally but not deployed. Deployment is explicitly outside current authorization.
2. **Payment runtime verification.** The Edge Functions cannot be served locally because Docker/Podman is unavailable. Source contract tests pass, but a real Edge runtime smoke test remains required after the deployment environment is available.
3. **Atomic withdrawal enforcement.** The repository has no withdrawal-balance RPC or schema capable of preventing concurrent over-withdrawals. The client recheck is implemented, but atomic financial enforcement requires an approved backend change.

Exact action for all three: review and execute `DEPLOYMENT_PACKAGE.md` against an approved isolated/hosted target, then run the listed verification queries. No live deployment is performed in this session.

## P1 — bounded functional evidence gaps

1. Complete one safe two-user read/write demonstration for delivery, chat/inbox, location, SOS, and admin synchronization using controlled QA records after the approved backend target is available.
2. Re-run the core journey matrix against the deployed current source: authentication/profile, driver approval, solo, carpool, delivery, Marketplace, payment, earnings/withdrawal, chat, location, SOS, and admin consistency.

The committed code fixes for known P1 logic defects are complete and covered by automated tests. These two items are verification dependencies, not permission to create live financial/emergency data.

## P2 — documented future improvements only

- Existing analyzer warnings/deprecations (70 diagnostics, no errors).
- Additional UI polish and broader exploratory scenarios beyond the core matrix.
- Enterprise security hardening deferred by the master task.

No new feature work or general audit is authorized in the closure phase.
