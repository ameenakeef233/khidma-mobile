## Approved deployment executed — 2026-12-08

Exactly `20261207000000_connected_campus.sql` (approved SHA-256 unchanged) deployed to `hxrhegbxpigijevoxydj`. Fresh private backup `/private/tmp/khidma-campus-backup-20261208022654/public.dump`; successful isolated restore in `khidma_07b_disposable_campus_restore9`, all 27 public counts matched, candidate migration passed against restored actual schema. Initial restore into restore8 stopped on an already-existing empty public schema; no hosted changes occurred until a fresh successful restore. Portable restore preserved policies/grants and used local auth-ID stubs; Auth/Storage are outside the public backup scope. Deployment verified all existing table data digests, public function definitions and RLS policies unchanged. No other migrations, Edge Functions or commits executed.

Next: hosted catalog verification, actual three-simulator campus journeys, security/history audit (never output secrets), analyzer triage and final regression. Do not replay migration. Latest user prohibits commits, pushes, credential rotation, destructive operations and history rewriting without further approval.

# Connected Campus deployment approval package — 2026-12-08

Status: READY FOR CONDITIONAL REVIEW, NOT DEPLOYED. No commits authorized by the latest instruction. This package supersedes external-sharing plans only; it does not reopen historical deployments.

## Exact scope

Target: Supabase `hxrhegbxpigijevoxydj`.

Apply exactly `supabase/migrations/20261207000000_connected_campus.sql` once, in its existing BEGIN/COMMIT transaction.

SHA-256: `e88901b4ab56436291480837236bc3821fec50e2de720f3f46eaa0f4959b13a3`.

No Edge Functions, website, external links, association files, authentication callback changes, existing-record backfills or unrelated migrations. In particular, `20261203000000_carpool_join_leave_window.sql` and the previously staged payment function remain excluded. Previously deployed November migrations must not be replayed. No blanket db push.

## Verified hosted state and compatibility

Read-only inspection using the existing Laravel connection verified the project identity, required column types, constraints and record counts. No campus tables/functions exist. Realtime publication exists; PostGIS is absent and not required. Notifications have no user-defined triggers and accept the new in-app invitation type/reference. No new external notification integration is introduced.

Counts: profiles 7; carpool rides 17; carpool bookings 12; listings 8; orders 7; solo bookings 50; deliveries 8; withdrawals 3. Repeat immediately before deployment and compare immediately afterwards, before QA mutations.

Sources read by campus functions: profiles (UUID, role 1/2/3, activity/name/avatar); carpool rides/bookings (existing statuses, timestamps, fare); listings (available/sold); transport bookings and delivery requests (participant IDs, lifecycle, payment status, recorded costs). No fare, payment, seat or existing lifecycle mutation is added. New Radar discovery is conservatively limited to more than five minutes before departure; this does not change the existing hosted join/leave RPC policy.

Existing clients work with the additive schema. New campus UI is disabled by default with `KHIDMA_CAMPUS_ENABLED=false`; only ignored development configuration currently enables it. Enable for the three QA clients after backend verification. Admin changes handle missing tables gracefully and protect Circle owners from account deletion. Owners must transfer or delete their Circle first; the new FK enforces this even for older clients. Existing account-deletion Edge code remains unchanged and may show a generic protected-record error on an old client.

## Affected database objects

Fourteen new tables, their PK/FK/check/unique constraints, indexes and fourteen SELECT policies:

- `campus_circles`, `campus_members`, `campus_connections`, `campus_blocks`
- `campus_invites`, `campus_plans`, `campus_responses`, `campus_saved_places`
- `campus_private_shares`, `campus_messages`, `campus_reads`, `campus_reports`
- `campus_public_points`, `campus_availability`

Fourteen functions: `campus_member(uuid)`, `campus_manager(uuid)`, `campus_blocked(uuid)`, `campus_connected(uuid)`, internal `campus_booking_summary(text,uuid,uuid)`, `campus_preview(text,uuid)`, `campus_action(text,jsonb)`, `campus_people(text)`, `campus_invitation(uuid)`, `campus_plan_rides()`, `campus_dashboard()`, `campus_thread(uuid,uuid,timestamptz,uuid)`, `campus_inbox()`, `campus_radar(double precision,double precision,double precision,double precision)`.

All tables have RLS. Client direct writes and anonymous RPC access are revoked. Authenticated mutation uses ownership/membership checks under one campus transaction advisory lock. The private source helper is not executable by authenticated clients. Recipient-only invitations require explicit consent and expire after seven days. Private status/paid-receipt shares expire after 24 hours, are revocable, and contain no route coordinates, contact details or gateway references. Circle removal revokes message-history access. Existing notifications receive only new invitation records when users create invitations; the migration itself inserts none.

Thirteen new tables join `supabase_realtime` (reports excluded). Source resources are read authoritatively. Polymorphic references are validated on access; deleting source content makes previews unavailable without deleting shared-message history. Public meeting points require explicit owner publication; no private coordinates are copied. Availability is opt-in, rounded, ten-minute TTL and shown only in groups of at least three.

## Local verification

Exact candidate applied successfully to fresh TCP-disabled PostgreSQL 17 database `khidma_07b_disposable_campus8`: 63 checks passed, plus five concurrency suites using six independent authenticated virtual SQL identities. These cover recipient authorization, RLS/grants, ownership, removal, expiry/revocation, duplicate requests, private receipt filtering, rollback, unread convergence and bounded Radar datasets. They do not prove hosted mobile behavior.

Recovered latest mobile regression: 130 tests passed; analyzer zero errors, 112 warning/info diagnostics; current in-app-only iOS simulator build passed. Laravel: 57 tests, 455 assertions passed. Final full reruns remain scheduled after hosted end-to-end checks.

## Mandatory backup and preflight gate

Approval does not waive these conditions. The November public-schema backup is historical, not a current restore point. PITR was previously unavailable and must not be assumed available now.

1. Recheck target identity, candidate hash, object-name collisions, dependencies, policies, publication and counts. Inspect actual schema, not migration history alone. Abort on any campus object collision or unexplained change.
2. Use existing authorized server-side database credentials without printing them. Set up a local owner-only libpq service/passfile if needed; never commit credentials or place passwords in command arguments. The following commands assume the verified service name `khidma-hosted` has been securely configured; it is not assumed to exist yet.
3. Create a fresh private logical backup before any hosted write:

```sh
umask 077
backup_dir=$(mktemp -d /private/tmp/khidma-campus-backup.XXXXXX)
pg_dump 'service=khidma-hosted' --format=custom --schema=public --no-owner --no-acl --file="$backup_dir/public.dump"
pg_restore --list "$backup_dir/public.dump" > "$backup_dir/manifest.txt"
shasum -a 256 "$backup_dir/public.dump" > "$backup_dir/SHA256SUMS"
```

4. Restore into a NEW disposable local PostgreSQL database with TCP disabled, never the hosted project. Prepare only local Supabase auth roles/functions and auth-ID stubs required by FK dependencies, using the established backup restoration procedure. Restore with `pg_restore --exit-on-error --no-owner --no-acl`; compare all public-table counts and existing function/constraint inventory. Apply this exact candidate to that restored copy and run verification SQL. Stop on restore or dependency failure.
5. This backup covers public data/schema, not Supabase Auth/Storage/platform services. Preserve separately the publication and grants/owner metadata omitted by the portable dump. Keep the artifact private, record its hash/location and successful restore evidence. If full recovery cannot be established, stop before deployment.

## Deployment execution AFTER explicit approval and successful gate

Prefer one verified owner connection with a short maintenance window; no user transactions are rewritten.

```sh
psql 'service=khidma-hosted' -X -v ON_ERROR_STOP=1 -f supabase/migrations/20261207000000_connected_campus.sql
psql 'service=khidma-hosted' -X -v ON_ERROR_STOP=1 -c "NOTIFY pgrst, 'reload schema';"
psql 'service=khidma-hosted' -X -v ON_ERROR_STOP=1 -f deployment/connected-campus/verify.sql
```

Alternatively execute the exact file as one transaction in the authenticated target project's SQL Editor, followed by the same reload and verification statements. Do not infer success from migration history. Record the executed file hash and catalog results without exposing credentials.

Expected verification: 14 tables with RLS; 14 explicit policies; 14 functions, anonymous execute false for all and authenticated execute false for the private helper; zero direct client write grants; 13 realtime tables; correct constraints; unchanged preexisting counts. Compare source data integrity and existing RPC signatures. On an unexpected integrity or permission failure stop QA writes and do not continue rollout.

## Recovery and known risks

Before COMMIT, any SQL failure rolls the migration back; ON_ERROR_STOP aborts further steps. Do not blindly retry after a connection loss: inspect actual object state first.

After COMMIT, safest recovery is disable the campus client flag/revert only the new local app rollout, retaining new records and protected ownership constraints. Do not drop tables or run a destructive down migration. Any required forward repair, grant change or data restoration needs separate explicit approval. A tested public backup supports scoped recovery, not an automatic whole-project rollback. Restore into an isolated database first and compare before proposing any hosted recovery action.

One global mutation lock intentionally serializes this small campus workload; concurrency tests establish correctness, not production-scale throughput. New client functionality cannot work before deployment. Catalog/RLS tests are not hosted end-to-end proof. No external domain or website is needed. Security audit of current source, tracked config, branches and history remains pending per the user's requested sequence; no key rotation or history rewrite is authorized.

## Post-approval finite verification

Use the original three scripts, existing QA accounts and clearly tagged synthetic campus records. Test: connection consent; create/edit Circle; recipient-only invite accept/decline/revoke/expire; member/admin/owner permissions and transfer/leave/removal; direct and Circle messages/unread; in-app resource opening and changing availability; private status/paid-receipt authorization/revocation; plans/responses without automatic booking; public Radar filters/viewport/recenter and private-location exclusion; existing booking chats; account switching/restart/reconnect. Verify corresponding hosted records. Exercise loading, success, error, empty, Retry and permission-denied states. No real payments, payouts, SOS or external messages.

Then rerun complete Flutter/Laravel/database suites and current-source build, conduct the requested secret-safe source/config/branch/history audit, fix confirmed issues and report passed/failed/blocked/untested separately. No commits, pushes, credential rotations, history rewrites or destructive operations without new explicit approval.
