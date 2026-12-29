# KHIDMA discovered issues - post-fix status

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
