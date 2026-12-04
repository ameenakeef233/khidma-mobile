# Authentication modes and QA accounts — 2026-12-04

## Implementation

Normal Login is the default on every unauthenticated visit, including after logout. It offers email/password, password visibility, validation, Sign In, and navigation to Create Account. Registration retains Name and Email, adds Confirm Password and visibility, and creates only normal-role profiles. Existing driver registration and approval remain the only driver path. Authentication errors and success use AppOverlay. Login removes earlier routes, and logout already signs out locally and removes all authenticated routes, disposing the user-scoped IndexedStack streams.

Quick Login is a separate switchable mode, compiled only when `KHIDMA_QUICK_LOGIN_ENABLED=true`. Driver 1, User 1, User 2 and User 3 each use the real Supabase password endpoint and normal profile lookup. No credentials are in tracked source. The four account emails/passwords and enable flag are stored only in ignored `dart_defines.json` for the existing development/demo scripts. A build without the flag shows Normal Login only. The preexisting Driver 1/User 1 credentials were retained in the ignored config. The script `run_user3.sh` was present untracked at task start, was not altered, and successfully launched the third configured iPhone.

`AuthService.register` stores the display name in Supabase Auth metadata. If signup returns a session, it inserts a role 1 profile under the new user's RLS identity. If the project's email verification configuration returns no session, registration directs the user to verify and sign in; the first authenticated sign-in creates the missing role 1 profile. No global verification setting, Auth admin bypass or hosted migration changed. A partial login that cannot establish its profile signs out instead of leaving a broken session.

## Authorized hosted QA accounts

Before creation, read-only queries found neither `user2@khidma.com` nor `user3@khidma.com` in `auth.users` or `profiles`. User 2 was created with the normal Supabase signup API, then signed in and inserted its profile under authenticated RLS. User 3 was created through the actual iPhone 17 Pro Max Register screen. Read-only joined `auth.users`/`profiles` verification found:

| Name | Email | Auth ID | Profile role | Email state |
| --- | --- | --- | --- | --- |
| User 2 | user2@khidma.com | 87461528-8893-4ecc-8d44-e6dc3febaeba | 1 (normal user) | confirmed |
| User 3 | user3@khidma.com | 47c55775-af6b-4f2f-aba0-3375a678255b | 1 (normal user) | confirmed |

The IDs are distinct. Neither account has a driver application. No existing account was changed. The current project's signup configuration issued a session and confirmed both emails; the code also handles verification-required projects without bypassing them.

## Evidence

- Three original scripts built and launched current development source concurrently: iPhone 17 Driver 1, iPhone 17 Pro User 1, iPhone 17 Pro Max User 2. Profile UI showed Driver and Student roles correctly. User 3 was registered on the Pro Max, displayed a Student profile, and later signed in through Quick Login. User 2 signed in with Normal Login and Quick Login after logout. Normal Mode returned by default after every logout.
- Actual invalid password for User 3 showed the Supabase invalid-credentials message and AppOverlay error. A successful User 2 Quick Login showed AppOverlay success. User 3's profile survived a hot restart. The three real preconfigured accounts and both new accounts authenticated through Supabase's password endpoint; no tokens were printed.
- Full Flutter suite: **117 passed**. Demo-config switch widget test and default-off widget test passed. Analyzer: **zero errors**, 79 existing warning/info diagnostics. iOS simulator build passed. Narrow-width/keyboard widget checks passed.
- Some deeper per-module account-switching states (existing bookings, inbox contents, earnings and realtime reconnect) were not populated for the new empty QA accounts and were not claimed as fresh end-to-end passes. Route disposal and role/profile refresh are covered by the existing implementation and observed profile switching.

No transportation, carpool, delivery, Marketplace, payment, admin or hosted backend code was changed. No migration or Edge Function was deployed. The pending payment function remains untouched.
