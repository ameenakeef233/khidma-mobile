# Account menu and driver job handover — 12 December 2026

Implemented and deployed to the existing KHIDMA Supabase project with explicit user approval in this chat. No commits or pushes.

## User-facing behavior

- Removed the global mode bar and its extra status-area background. Home avatar opens an account bottom sheet; Profile has a mode card; pushed pages have a compact account action in their app bars. Both modes use the existing espresso, cream and terracotta palette.
- The same account retains its approved driver role while switching Normal/Driver. Existing bookings and jobs remain saved.
- Drivers can send a ten-minute handover offer from an eligible solo, delivery or carpool job detail. Driver Hub and the work homepage link to incoming/outgoing handovers.
- Sharing does not change the assignment. The named, currently approved recipient must enter Driver mode and explicitly accept. The sender can cancel; the recipient can decline. Expiry or a changed job leaves the original assignment intact.
- Handover is available before a trip starts or purchase costs/receipt are recorded. Unpaid jobs and verified ToyyibPay prepayments are supported; collected cash/unverified paid jobs cannot transfer. Existing fare, payment, route, seat and booking identifiers are preserved.
- Acceptance updates the assignment and its previous-driver/timestamp marker in the same transaction as customer notifications. Customers see **Driver telah ditukar** in notifications and job tracking/detail screens. Both drivers receive acceptance confirmation.

## Backend

Exact migration: `supabase/migrations/20261213000000_driver_job_handoffs.sql`.

SHA-256: `5ee7e93cdf9edaee294e88ccd39a441c78d40e1c7f2714e31d783bf6a9e5e524`.

Adds `job_handoffs`, six nullable source marker columns, three authenticated RPCs and four non-executable internal helpers. Participant-only RLS permits handover reads; all direct client writes are revoked. Anonymous RPC access is revoked. The new table participates in realtime.

Offer/response lock the source row before the offer row. One partial unique index limits each job to one pending recipient. Acceptance rechecks ownership, approval, mode, expiry, customer exclusion, eligible lifecycle/payment and a fingerprint of job terms. Retry acceptance returns the decided record without repeating assignment or notifications. Driver job streams re-read authoritative rows when handover events arrive, with the existing polling fallback.

Historical previous-driver references use `ON DELETE SET NULL`; handover participant references cascade on profile deletion so this feature does not introduce an additional account-deletion block.

## Verification

- 185 Flutter tests passed with Connected Campus enabled.
- 25 authenticated SQL/RLS/lifecycle assertions passed against an isolated copy of the actual public schema.
- Seven concurrency/integrity scenarios passed: competing recipients; simultaneous acceptance retries; trip-start race; purchase-after-offer; changed fare/route terms; collected/unverified payment rejection; preservation of verified online prepayments.
- iOS simulator debug build passed; the three existing QA simulators were updated without clearing their sessions. The rendered home screen was inspected to confirm removal of the global bar.
- An authenticated live REST smoke check verified handover SELECT/profile joins and guarded RPC availability. No real job was offered, accepted or reassigned during hosted QA.

## Deployment evidence

A fresh private public-schema/data backup was restored into a new TCP-disabled local database. All 44 existing public-table digests and all old function definitions matched after normalizing timezone, float output and collation. The exact candidate applied to the restored copy without changing old data or RPC definitions.

Applied only this migration to live after the approved tests. Postflight verified unchanged digests for all 44 old tables, unchanged old RPC definitions, six source columns, an empty handover table, RLS, grants, helper privacy and realtime membership. PostgREST schema cache was reloaded.

Private backup and execution evidence: `/private/tmp/khidma-job-handoff/live-backup/` and `/private/tmp/khidma-job-handoff/DEPLOYED.json`. Credentials and auth tokens are not included in repository documentation or logs. Do not replay this migration.
