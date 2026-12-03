# Migration status

2026-12-03: new `20261203000000_carpool_join_leave_window.sql` is **local only / pending separate approval**. It replaces join/leave RPCs for the five-minute join and warning-based late leave policy, adds an in-app driver leave notice, and preserves existing data. Isolated PostgreSQL lifecycle, cutoff and concurrency tests passed. Do not replay previously deployed instant-join or lifecycle migrations. See `CARPOOL_POLICY_2026-12-03.md` for compatibility, order and recovery.

Phase 2 read-only reconciliation completed 2026-11-30 against hosted project `hxrhegbxpigijevoxydj` (PostgreSQL 17.11). The `supabase_migrations` schema/history table is absent, so actual hosted objects are authoritative. No live deployment was performed or authorized. Do not run blanket db push.

- Migrations 20261119000000 and 20261125000000 are already present and compatible: hosted instant-join and lifecycle RPCs plus `in_progress` status checks match the local intent. Do not replay them.
- Migrations 20261126000000 through 20261126040000 are pending by object inspection: driver cancellation, active-booking guard, Marketplace order, Marketplace delivery, and Marketplace in-person RPCs are absent.
- Hosted `marketplace_orders_listing_id_fkey` currently uses `ON DELETE CASCADE`; 20261126050000 is pending and changes it to `RESTRICT` after an order-count/data preflight.
- 20261129000000 is pending. The hosted six-argument delivery RPC is absent, so the local migration now uses `DROP FUNCTION IF EXISTS` before creating the seven-argument quote contract. Coordinated client rollout remains required.
- 20261130000000 is a new pending atomic withdrawal migration. It adds `request_withdrawal`/`cancel_withdrawal`, locks the approved driver's profile row, derives authoritative earnings, serializes concurrent requests, and revokes direct client withdrawal writes. Local sequential and concurrency fixtures pass.

2026-11-30: hosted `create-payment` v18 and `toyyibpay-callback` v31 were downloaded into a disposable directory and compared read-only; both lack current source protections and require deployment. Hosted `delete-account` v7 matches local source. No hosted schema, function, or financial state was changed.

2026-11-30 controlled deployment attempt: stopped before execution because `supabase backups list` reported `pitr_enabled=false`, no backup list, and empty physical-backup metadata. Existing hosted active/pending transaction rows also require QA/real-workflow classification. No migration, function deployment, or hosted write was issued.

2026-11-30 manual recovery artifact: private public schema/data logical dump created and SHA-256 verified; restored successfully in disposable TCP-disabled PostgreSQL 17 with local-only hosted-role/auth stubs (29 tables, 20 functions, 6 Marketplace orders, 2 withdrawals). Hosted active/pending rows remain unchanged and unclassified because route/payment data looks like ordinary user workflows. Awaiting one consolidated owner classification before any hosted write.

2026-11-30 owner classification resolved: all active/pending rows are QA fixtures and must be preserved. Applied migrations `20261126000000`, `20261126010000`, `20261126020000`, `20261126030000`, `20261126040000`, `20261126050000`, `20261129000000`, and `20261130000000` in order; each immediate object verification passed. Skipped already compatible instant join/lifecycle. Final Marketplace/delivery/withdrawal record counts remained 6/6/2. Deployed create-payment v19 and toyyibpay-callback v32 only.
