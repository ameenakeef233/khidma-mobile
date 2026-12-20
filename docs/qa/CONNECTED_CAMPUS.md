## Approved deployment executed — 2026-12-08

Exactly `20261207000000_connected_campus.sql` (approved SHA-256 unchanged) deployed to `hxrhegbxpigijevoxydj`. Fresh private backup `/private/tmp/khidma-campus-backup-20261208022654/public.dump`; successful isolated restore in `khidma_07b_disposable_campus_restore9`, all 27 public counts matched, candidate migration passed against restored actual schema. Initial restore into restore8 stopped on an already-existing empty public schema; no hosted changes occurred until a fresh successful restore. Portable restore preserved policies/grants and used local auth-ID stubs; Auth/Storage are outside the public backup scope. Deployment verified all existing table data digests, public function definitions and RLS policies unchanged. No other migrations, Edge Functions or commits executed.

Next: hosted catalog verification, actual three-simulator campus journeys, security/history audit (never output secrets), analyzer triage and final regression. Do not replay migration. Latest user prohibits commits, pushes, credential rotation, destructive operations and history rewriting without further approval.

# Connected Campus — current in-app-only scope (2026-12-07)

## Latest recovery — 2026-12-08 (supersedes older pending steps below)

Worktrees preserved. Mobile HEAD `c0356e2`; admin HEAD `15aaccc`; no new commits, push, deployment, key rotation or history rewrite. Sharing remains in-app only. Native platform configuration/auth callbacks/dependencies have no diff from baseline. User-owned `run_iphone.sh` remains untouched.

Exact migration hash and approval/recovery steps are in `CONNECTED_CAMPUS_DEPLOYMENT.md`. Read-only hosted inspection confirms no campus tables/functions, compatible source types/constraints and no notification triggers. Fresh local database `khidma_07b_disposable_campus8`: **63 SQL checks and five six-client concurrency suites passed**. Logs: `/private/tmp/khidma-campus-sql8.log`, `/private/tmp/khidma-campus-concurrency8.log`.

Recovered final source tests: **130 Flutter pass**, analyzer **0 errors / 112 warning-info diagnostics**, iOS simulator build **pass**; **57 Laravel tests / 455 assertions pass**. Build log `/private/tmp/khidma-campus-inapp-build2.log`; full test logs `/private/tmp/khidma-campus-final-tests.log` and `/private/tmp/khidma-campus-final-admin.log`. A notification-icon switch compile defect was fixed before these successful results.

Graphical evidence: original three scripts launched current source. Actual interaction occurred on iPhone 17, 17 Pro, 17 Pro Max and 17e, not six fully tested clients. Additional Air/iPad app launches were attempted but not graphically verified (Air boot reported a data-migration failure). On 17: Circle form error feedback retained input, existing booking chats opened, User 1 logout and Driver 1 login refreshed profile/role. On Pro: Google map, category selection, search-area retry and corrected error-only state rendered. On 17e: User 3 login, narrow Home/Explore and internal delivery-service sharing controls opened. Prior Pro Max: User 2 login/Home/Explore. No successful hosted campus lifecycle is claimed. Radar screenshot: `/private/tmp/khidma-campus-radar-20261207.png`.

Exact next action: STOP for explicit approval of the single campus migration. After approval, establish a fresh recoverable backup with isolated restoration, deploy only the approved file, then complete three-simulator hosted journeys, full regression and the newly requested credential/history audit. External sharing/websites remain deferred, not blockers. Current implementation checkboxes below describe code presence, not hosted acceptance.

## Baseline and preservation

Mobile baseline `c0356e2`, admin `15aaccc`; preserve user-owned untracked `run_iphone.sh`. Baseline Flutter suite: 117 passing. Hosted schema was inspected read-only. No PostGIS; existing driver coordinates have no freshness timestamp; Marketplace pickup coordinates are private. Existing staged payment Edge Function and pending carpool-policy migration remain outside this task and undeployed.

## Scope revision — supersedes external-link plans

Sharing stays entirely inside Khidma. Removed only this task's external share channel, copy-link/native OS sharing, URL router, website/fallback files and association templates. Restored native files, main entry point, dependency declarations and lockfile to the inspected baseline; the existing iOS `khidma` scheme and Supabase authentication callbacks remain intact. No existing website or admin routes were removed.

The undeployed migration now uses recipient-addressed in-app invitations without URL tokens, and revocable recipient-authorized private shares delivered atomically as messages. External sharing, HTTPS domains and websites are deferred, not completion blockers.

## Finite remaining checklist

- [x] UX/navigation implementation: Home, Explore, Community, Inbox, Profile; direct service access, existing active summaries/AI entry; recent/saved destinations.
- [x] In-app structured sharing and original-resource navigation; direct and Circle conversations; scoped private status/paid receipt sharing.
- [x] Circle creation/edit/membership/ownership, consent-based invitations, plans/responses, blocking/reporting, administrator report queue.
- [x] Radar map/filter/viewport/cluster/recenter implementation; explicit public meeting points; coarse opt-in driver availability (minimum three, ten-minute expiry).
- [x] Revised migration, hosted read-only dependencies, RLS/grants and six-client concurrency verified locally (63 SQL checks + five suites).
- [ ] Complete targeted UI/permission checks and fix confirmed defects, including admin ownership deletion handling.
- [ ] Current-source build and actual graphical checks across up to six existing simulators, reported separately from virtual clients.
- [ ] One consolidated final Flutter/Laravel/database regression pass.
- [x] Exact deployment approval package prepared: `CONNECTED_CAMPUS_DEPLOYMENT.md`.
- [ ] Explicit deployment approval, fresh tested backup, hosted deployment and three-simulator end-to-end verification.
- [ ] Post-deployment regression and requested secret-safe security audit.
- [ ] Commits require separate approval under the latest instruction; do not commit.

## Evidence so far (do not conflate with hosted UI completion)

- Previous scoped source built successfully: `/private/tmp/khidma-campus-build.log`. New in-app-only source requires final rebuild.
- 56 isolated SQL checks passed on prior revision in `khidma_07b_disposable_campus4`; revised run `campus5` passed lifecycle checks but hit a renamed psql variable in the private-share fixture (corrected; rerun pending).
- Five earlier concurrency suites passed with six independent authenticated virtual PostgreSQL clients. These were not graphical devices.
- Revised Flutter targeted suite: 13 passed (`/private/tmp/khidma-campus-widget4.log`); analysis had no compilation errors before latest tiny notification change.
- Confirmed and fixed a dialog controller disposal assertion with regression coverage; also corrected Radar displaying an empty result alongside a backend error.
- Original driver/user/user3 scripts launched. User build first encountered a simultaneous Xcode copy collision; sequential retry succeeded. Three application sessions exist; graphical inspection so far only iPhone 17 Pro Max: QA User 2 login, Home/Explore navigation, Google Map rendering, filters and missing-backend error. No Circle/hosted data lifecycle is claimed passed.

## Runtime and exact next action

Isolated PostgreSQL 17: data `/private/tmp/khidma-campus-pg-data`, Unix socket `/private/tmp/khidma-campus-pg-socket`, port 55438, TCP disabled. Disposable databases only. `KHIDMA_CAMPUS_ENABLED` defaults false; existing ignored `dart_defines.json` enables it for controlled development builds, no credentials committed.

Next: rerun revised SQL/private sharing/concurrency tests in a fresh disposable database; finish admin targeted tests; rebuild/relaunch original simulators sequentially and add three existing devices if memory permits; verify in-app sharing screens, error/recovery, account switching and layout. Complete deployment package and local commits, then request one approval for exactly the new campus migration. No hosted migration, Edge deployment or hosted campus mutation has occurred. Full live Circle/Radar/sharing/realtime journeys cannot run until approved schema deployment.
