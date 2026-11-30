# KHIDMA consolidated backend deployment package

Prepared 2026-11-30. This package is review-ready and intentionally **not executed**.

## Scope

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

The final migration changes the Marketplace delivery RPC contract from six to seven arguments and requires the current mobile client (`1b458d4` and later).

### Edge Functions

- `create-payment`: requires a user JWT, validates caller-scoped server amounts, then creates a ToyyibPay bill. Current client compatibility: `6ac0d01`, `5db585d`.
- `toyyibpay-callback`: POST-only, validates the documented ToyyibPay MD5 callback hash, applies unpaid/state guards, and prevents linked delivery status regression. Current source: `7cfd54f`.
- `delete-account`: existing authenticated account deletion endpoint; current client clears its local session after success (`d42faf3`).

## Deployment order

1. Freeze the hosted database and function release versions; take a metadata/schema backup.
2. Reconcile hosted migration history against all nine local files. Do not replay migrations already present.
3. Apply migrations 1–9 in filename order using the approved migration mechanism.
4. Deploy `create-payment`, `toyyibpay-callback`, and `delete-account` together.
5. Confirm function secrets/configuration: ToyyibPay secret/category/base URL/callback URL, Supabase URL, and required publishable/secret keys. Never print values.
6. Run verification queries and the no-real-payment callback smoke test.
7. Only then run the final two-user simulator/admin matrix.

## Client/backend compatibility

- Mobile must be at least commit `5db585d`.
- Marketplace delivery checkout sends `p_expected_price` and the seven-argument RPC call.
- Payment calls include an authenticated user session; anonymous calls must be rejected.
- Callback tests must use signed synthetic payloads only; do not use a real bill or payout.

## Preflight checks

- Confirm target project/environment and current migration history.
- Confirm backups and a rollback owner.
- Confirm Edge runtime can load `node:crypto` and the Supabase server context used by the callback/payment functions.
- Confirm RLS policies allow caller-scoped payment reads without exposing other users.
- Confirm no pending real payments, payouts, or emergency workflows are active.
- Confirm the withdrawal schema/RPC decision has been approved; this repository currently has no atomic balance RPC.

## Verification queries/checks

- Inspect `pg_proc` for the final `create_marketplace_delivery_order` signature and all lifecycle RPCs.
- Verify duplicate Marketplace delivery attempts produce one order and one delivery request.
- Verify stale expected price and incorrect fare are rejected.
- Verify two concurrent chat/meetup/delivery checkout attempts produce one consistent order/linkage.
- Verify a signed success callback marks only an unpaid eligible record and a repeated callback is a no-op.
- Verify an invalid callback hash returns 401 and changes no rows.
- Verify `create-payment` rejects an amount mismatch with 409.
- Verify withdrawal atomicity using the approved RPC/schema fixture before allowing financial demonstrations.

## Recovery

- Stop the release if any migration or function smoke check fails.
- Do not run blanket `db push` or destructive down migrations.
- Restore the recorded database backup only under the deployment owner’s change procedure.
- Revert Edge Functions to the previous version if callback/payment smoke checks fail.
- Keep the current mobile client out of the demonstration until the seven-argument RPC and payment function are both available.

## Known risks

- Hosted migration history has not been reconciled in this workspace.
- Local Edge serving is blocked by missing Docker/Podman.
- Withdrawal atomic enforcement is not represented in the repository.
- No real payment, payout, emergency call, or live destructive operation is authorized by this task.
