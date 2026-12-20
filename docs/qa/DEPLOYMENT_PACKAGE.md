> **Latest status — 12 December 2026:** pickup-only carpool (Radar v3) and distinct Home/Explore behavior supersede the earlier paired-public-destination flow. See [current pickup/Home report](PICKUP_HOME_2026-12-12.md). The forward migration is deployed and existing data/policies were preserved.

> **Latest status — 11 December 2026:** user-approved app polish and Radar/scoped-delivery rollout are documented in [the current report](APP_POLISH_DEPLOYMENT_2026-12-11.md). Production Radar v2 and the UiTM Jasin catalogue are deployed; existing data and policies were preserved. Three hosted native acceptance tests also passed and their temporary QA records were cleaned. Earlier deployment holds and next-action instructions in this file are historical and must not be replayed.

# Current campus package — 2026-12-08

The new in-app-only proposal is in [CONNECTED_CAMPUS_DEPLOYMENT.md](CONNECTED_CAMPUS_DEPLOYMENT.md). It requires fresh explicit approval and a tested current backup. Historical approvals/deployments below do not authorize it. No hosted changes or local commits have been made for this task.

# KHIDMA consolidated backend deployment package

Prepared and reconciled against the linked hosted project on 2026-11-30. The approved package was subsequently executed as recorded below; the predeployment instructions remain for historical traceability. Do not rerun the migrations or Edge deployments.

Execution update 2026-11-30: owner classified active/pending records as preserved QA fixtures. The verified manual backup and final record preflight passed. Exactly eight authorized pending migrations were applied and individually verified; only `create-payment` and `toyyibpay-callback` were deployed (versions 19 and 32). Hosted record counts stayed unchanged. Runtime rejection probes returned callback GET 405, invalid hash 401, anonymous payment 401. Earlier preflight sections below are retained as historical evidence.

Recovery scope: the manual dump covers the hosted `public` schema and its data. Its isolated restore used local auth stubs and verified the affected public records; it is not a full snapshot of Supabase Auth, Storage, or platform-managed schemas. It predates the approved migration and remains available at the recorded private path. A whole-project PITR restore point was not available.

## Controlled deployment preflight — 2026-11-30

Deployment was **not started**. The authenticated `supabase backups list --project-ref hxrhegbxpigijevoxydj --output json` check returned `pitr_enabled: false`, `backups: null`, and empty physical-backup metadata. A current recoverable backup/PITR restore point therefore could not be confirmed, so the mandatory safety gate failed before any hosted write. The recovery owner must establish and verify a backup/PITR restore point before resuming.

The final read-only workflow check also found existing active/pending rows (including unpaid accepted transport/carpool/delivery records and pending Marketplace orders). These records must be classified as QA versus genuine user workflows before deployment; no state was changed.

## Scope

## Manual backup and isolated restore — 2026-11-30

- Private logical public schema/data backup: `/private/tmp/khidma-manual-backup.sh8Ejw/` (directory mode 700; files mode 600).
- SHA-256: schema `2df8e389a508a33b25d974fe457140bdc0ea9ecb46e9486ea227e5be0322307b`; data `1ccbb9701e0fa3fbcb8de2542160d982c63ba3a2348a79a67bf266daf861e1d0`.
- Restored into disposable TCP-disabled PostgreSQL 17 database `khidma_backup_restore_20261130102929` using local-only owner/auth stubs. Restore succeeded: 29 public tables, 20 public functions, 6 Marketplace orders, 2 withdrawal requests.
- This logical backup is the recovery artifact for this controlled run. Supabase-managed metadata still reports `pitr_enabled=false` and no listed physical backup.

## Active/pending record classification gate — 2026-11-30

Read-only classification found 36 transport rows matching the active/unpaid filter, 6 carpool bookings, 5 delivery requests, and 6 pending Marketplace orders. The newest matching rows are from 2026-11-26; many accepted/unpaid rows date from August–October. Their ordinary campus routes and payment states do not provide an unambiguous QA marker. No pending/processing withdrawal exists (2 historical withdrawals are cancelled). Do not alter or delete these records. Deployment remains paused until the owner classifies them as disposable QA fixtures or preserved genuine workflows.

## Hosted reconciliation evidence — 2026-11-30

- Project identity: `hxrhegbxpigijevoxydj` (`KHIDMA`), region `ap-southeast-1`, status `ACTIVE_HEALTHY`, PostgreSQL `17.11`. Read-only Management API queries confirmed the target; no hosted writes were issued.
- `supabase_migrations.schema_migrations` and its schema are absent. The nine local migration IDs therefore cannot be classified from history and were reconciled by actual objects.
- Hosted carpool state contains `join_carpool_ride(uuid, integer)`, `leave_carpool_ride(uuid)`, `start_carpool_ride(uuid)`, and `complete_carpool_ride(uuid)` plus the `in_progress` lifecycle checks. These match migrations 1–2 sufficiently to skip replay. `cancel_carpool_ride(uuid)` is absent, so migration 3 is pending.
- Hosted active-booking guard triggers are absent, so migration 4 is pending.
- Hosted Marketplace order, six-argument delivery, in-person, and seven-argument quote RPCs are absent. Migrations 5–7 and 9 are pending; migration 9 supersedes the six-argument contract and now safely drops it only if present.
- Hosted `marketplace_orders_listing_id_fkey` is present with `ON DELETE CASCADE`, not the local protected-history `RESTRICT` definition. Migration 8 is pending and requires an order-count/data preflight before changing the action.
- Hosted withdrawal schema is `withdrawal_requests(id, driver_id, amount, bank_name, account_number, account_holder_name, status, created_at, processed_at)`; earnings are derived from the four paid/completed source tables. No withdrawal RPC exists. Migration 10 is pending.
- Hosted Edge Functions: `create-payment` v18 and `toyyibpay-callback` v31 differ from current source; `delete-account` v7 matches current source. Only the first two require deployment.
- Read-only data preflight returned 6 Marketplace orders (2 linked deliveries, 0 null listing IDs), 6 delivery requests, and 2 withdrawal requests. This is compatible with the planned FK action change, but the counts must be rechecked immediately before deployment.

### Migration classification

| Migration | Hosted classification | Required action |
|---|---|---|
| 20261119000000 instant carpool join | Already applied, compatible | Skip; retain object-level evidence |
| 20261125000000 carpool trip lifecycle | Already applied, compatible | Skip; retain object-level evidence |
| 20261126000000 carpool driver cancellation | Pending | Apply |
| 20261126010000 active transport booking guard | Pending | Apply |
| 20261126020000 Marketplace order RPC | Pending | Apply |
| 20261126030000 Marketplace delivery RPC | Pending | Apply |
| 20261126040000 Marketplace in-person RPC | Pending | Apply |
| 20261126050000 preserve order history | Pending; hosted FK is incompatible (`CASCADE`) | Apply after data preflight |
| 20261129000000 Marketplace delivery quote | Pending; six-argument RPC absent | Apply modified `IF EXISTS` drop |
| 20261130000000 atomic withdrawal | Pending | Apply with current mobile client |

### Database migrations, in order

1. `20261119000000_instant_carpool_join.sql`
2. `20261125000000_carpool_trip_lifecycle.sql`
3. `20261126000000_carpool_driver_cancellation.sql`
4. `20261126010000_active_transport_booking_guard.sql`
5. `20261126020000_marketplace_order_rpc.sql`
6. `20261126030000_marketplace_delivery_rpc.sql`
7. `20261126040000_marketplace_in_person_rpc.sql`
8. `20261126050000_marketplace_preserve_order_history.sql`
9. `20261129000000_marketplace_delivery_quote.sql`
10. `20261130000000_atomic_withdrawal.sql`

Migrations 1 and 2 are already present as compatible hosted objects and must be skipped, not replayed. Migration 9 uses `DROP FUNCTION IF EXISTS` because the hosted six-argument Marketplace delivery RPC is absent. Migration 10 adds the protected withdrawal/cancellation RPCs and revokes direct client withdrawal writes. The current mobile client is required after migrations 9–10.

### Edge Functions

- `create-payment`: **deploy required**. Hosted version 18 lacks caller authentication and server-side amount validation; deploy the current source from `supabase/functions/create-payment/index.ts`.
- `toyyibpay-callback`: **deploy required**. Hosted version 31 lacks POST/hash/replay/state guards; deploy the current source from `supabase/functions/toyyibpay-callback/index.ts`.
- `delete-account`: **no deployment required**. Hosted version 7 source matches the local function; the client-only session cleanup is in `d42faf3`.

## Deployment order

1. Freeze the hosted database and function release versions; take a metadata/schema backup.
2. Reconcile hosted objects, not migration history alone: the hosted migration schema/table is absent. Skip migrations 1–2 because compatible carpool RPCs/constraints are present; apply 3–10 in order, with migration 9's `IF EXISTS` drop.
3. Before applying migration 8, verify the order count and confirm the existing `marketplace_orders_listing_id_fkey` cascade-to-restrict change preserves all current rows.
4. Apply migrations 3–10 using the approved SQL Editor/migration mechanism; do not use blanket `supabase db push`.
5. Deploy only `create-payment` and `toyyibpay-callback`. Do not redeploy unchanged `delete-account`.
6. Confirm function secrets/configuration: ToyyibPay secret/category/base URL/callback URL, Supabase URL, and required publishable/secret keys. Never print values.
7. Run verification queries and the no-real-payment callback smoke test.
8. Only then run the final two-user simulator/admin matrix.

## Executable commands after approval

Run from the mobile repository, with the linked ref verified and a recorded backup/PITR point:

```bash
supabase db query --linked --project-ref hxrhegbxpigijevoxydj --file supabase/migrations/20261126000000_carpool_driver_cancellation.sql
supabase db query --linked --project-ref hxrhegbxpigijevoxydj --file supabase/migrations/20261126010000_active_transport_booking_guard.sql
supabase db query --linked --project-ref hxrhegbxpigijevoxydj --file supabase/migrations/20261126020000_marketplace_order_rpc.sql
supabase db query --linked --project-ref hxrhegbxpigijevoxydj --file supabase/migrations/20261126030000_marketplace_delivery_rpc.sql
supabase db query --linked --project-ref hxrhegbxpigijevoxydj --file supabase/migrations/20261126040000_marketplace_in_person_rpc.sql
supabase db query --linked --project-ref hxrhegbxpigijevoxydj --file supabase/migrations/20261126050000_marketplace_preserve_order_history.sql
supabase db query --linked --project-ref hxrhegbxpigijevoxydj --file supabase/migrations/20261129000000_marketplace_delivery_quote.sql
supabase db query --linked --project-ref hxrhegbxpigijevoxydj --file supabase/migrations/20261130000000_atomic_withdrawal.sql
supabase functions deploy create-payment --project-ref hxrhegbxpigijevoxydj --use-api
supabase functions deploy toyyibpay-callback --project-ref hxrhegbxpigijevoxydj --use-api
```

Do not execute these commands in Phase 2 preparation. The first two carpool migrations are deliberately omitted because their compatible definitions are already hosted; `delete-account` is deliberately omitted because hosted v7 matches local source.

## Client/backend compatibility

- Mobile must be at least commit `5db585d`.
- Marketplace delivery checkout sends `p_expected_price` and the seven-argument RPC call.
- Payment calls include an authenticated user session; anonymous calls must be rejected.
- Callback tests must use signed synthetic payloads only; do not use a real bill or payout.

## Preflight checks

- Confirm target project/environment and current migration history.
- Confirm backups and a rollback owner.
- Confirm Edge runtime can load `node:crypto` and the Supabase server context used by the callback/payment functions.
- ToyyibPay's official [API Reference](https://toyyibpay.com/apireference/) documents POST callback fields (`status`, `order_id`, `refno`, `hash`) and MD5 validation as `MD5(userSecretKey + status + order_id + refno + "ok")`; the committed callback implementation matches that formula and rejects invalid signatures before mutation.
- Confirm RLS policies allow caller-scoped payment reads without exposing other users.
- Confirm no pending real payments, payouts, or emergency workflows are active.
- Confirm the new withdrawal RPC migration has been reviewed. It locks the driver's profile row, derives earnings from the hosted tables, accounts for pending/processed claims, and revokes direct client INSERT/UPDATE/DELETE while leaving the admin database role unaffected.
- Confirm a current database backup/PITR restore point and rollback owner in the Supabase dashboard. The CLI/API inspection available here does not expose backup availability, so this is a mandatory approval-time check.

## Verification queries/checks

- Inspect `pg_proc` for the final `create_marketplace_delivery_order` signature and all lifecycle RPCs.
- Verify duplicate Marketplace delivery attempts produce one order and one delivery request.
- Verify stale expected price and incorrect fare are rejected.
- Verify two concurrent chat/meetup/delivery checkout attempts produce one consistent order/linkage.
- Verify a signed success callback marks only an unpaid eligible record and a repeated callback is a no-op.
- Verify an invalid callback hash returns 401 and changes no rows.
- Verify `create-payment` rejects an amount mismatch with 409.
- Verify `request_withdrawal` and `cancel_withdrawal` signatures, grants, and revoked table writes.
- Verify valid, insufficient, invalid, unauthorized, cancellation, rollback, and concurrent withdrawal cases; the disposable local fixture and concurrency test already pass.

## Recovery

- Stop the release if any migration or function smoke check fails.
- Do not run blanket `db push` or destructive down migrations.
- Restore the recorded dashboard backup/PITR point only under the deployment owner’s change procedure; do not use destructive down migrations.
- Revert Edge Functions to the recorded hosted versions (create-payment v18, toyyibpay-callback v31) if callback/payment smoke checks fail.
- Keep the current mobile client out of the demonstration until the seven-argument RPC and payment function are both available.

## Known risks

- Hosted migration history schema is absent, so object-level reconciliation is authoritative; manually applied objects are not represented in migration history.
- Local Edge serving is blocked by missing Docker/Podman; hosted source was downloaded and compared read-only.
- Existing hosted Marketplace listing history currently uses `ON DELETE CASCADE`; migration 8 changes it to `RESTRICT` and must be reviewed against the current order count before execution.
- No real payment, payout, emergency call, or live destructive operation is authorized by this task.
