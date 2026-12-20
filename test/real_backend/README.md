# Real create-to-Radar acceptance

This setup uses actual HTTP requests, PostgREST 16.8, PostgreSQL 17, source-table INSERT/UPDATE, restored RLS policies, and the candidate migrations. It does not use `MockClient`, predefined map rows, an in-memory business backend, or injected change events. QA users and test purchases are deliberately local; no live customer purchase, payment, production booking or deployment is involved.

The local schema was restored from the existing inspected **schema-only** public backup, without user data. The four test identities receive signed local JWTs with the ordinary `authenticated` role. Real PostgREST verifies signatures and applies restored ownership/RLS checks. This does not claim hosted GoTrue/Auth, Storage or Supabase Realtime acceptance.

## Current services

- PostgreSQL: Unix socket `/private/tmp/khidma-campus-pg-socket`, port 55438, TCP disabled.
- Disposable DB: `khidma_07b_disposable_radar_real1`.
- PostgREST: `127.0.0.1:55441`.
- Gateway: `127.0.0.1:55442`, forwarding `/rest/v1` exclusively to that local PostgREST server.
- Only Google location and compute-route requests are relayed to the existing read-only map functions. All business writes remain local. The gateway allowlist blocks payment, email, account deletion, and other hosted functions.
- No local realtime daemon is installed. The existing authoritative 15-second polling fallback is tested with real source changes; native WebSocket fan-out is not simulated or claimed as tested.

The database starts with no rides, listings or deliveries. Public location seeds and local QA identities are configuration, not generated activity or popularity counts.

## Reproduction

Use a new empty database whose name starts with `khidma_07b_disposable_radar_real`. `bootstrap.sql` refuses any other database or a TCP-enabled PostgreSQL cluster. Supply the existing inspected public **schema-only** backup at `/private/tmp/khidma-radar-real/actual_schema.sql`, omitting its redundant `CREATE SCHEMA public;` statement, then run `bootstrap.sql` with `psql -v ON_ERROR_STOP=1` on the isolated socket. The script applies the three Connected Campus/scoped Radar/automatic source migrations and the reviewed UiTM Jasin seeds locally only.

`configure.py` generates private local config and 24-hour local JWTs in `/private/tmp/khidma-radar-real/`. It refuses to overwrite an existing configuration. No token or signing secret belongs in Git.

Start the official digest-verified PostgREST binary and the gateway in separate local terminals:

```sh
DYLD_LIBRARY_PATH=/opt/homebrew/opt/postgresql@17/lib/postgresql /private/tmp/khidma-radar-real/postgrest /private/tmp/khidma-radar-real/postgrest.conf
python3 test/real_backend/gateway.py
```

Run native acceptance on the existing simulator:

```sh
flutter run -d D28F4CFE-9A88-4533-8C3A-DF9947776120 -t test/real_backend/acceptance.dart --dart-define-from-file=/private/tmp/khidma-radar-real/app_defines.json
python3 test/real_backend/verify_security.py
```

For manual testing, run the actual KHIDMA application widgets/services against this backend:

```sh
flutter run -d D28F4CFE-9A88-4533-8C3A-DF9947776120 -t test/real_backend/app.dart --dart-define-from-file=/private/tmp/khidma-radar-real/app_defines.json
```

The `LOCAL DB` banner distinguishes it from the normal production-configured `lib/main.dart` build. The normal entry point and hosted configuration are unchanged.

## Assertions

- Actual Create Carpool form → source row with server-generated UUID → public map marker with the same UUID, without any second public-pin insert.
- Actual Marketplace create form → persisted listing → correct public meetup/product/price on map; sold source changes remove the marker automatically.
- Actual food booking form plus existing runner acceptance/purchase/start/complete service methods → completed persisted requests from three distinct local accounts → food aggregate increases by exactly three and the public restaurant marker appears.
- Raw private route fields, delivery instructions, individual order IDs and customer destinations are absent from the Radar projection.
- Real REST RLS/JWT checks reject other-owner updates, catalogue writes, anonymous discovery and forged JWTs.

Automated tests use Flutter's live binding with `overrideHttpClient=false`, so network traffic reaches the real local backend. The native Google Map is used. Test receipt files are local QA fixtures; no real goods or funds move.


## Whole-app acceptance

`experience_acceptance.dart` checks the five main campus tabs, Explore shortcuts and service return paths, 26 service/support pages, plus actual local solo and carpool lifecycle transitions. Its local fixture mirrors the independently verified existing hosted table grants. It creates no external messages, payments or emergencies. Run it with the same local defines as above. The separate `test/hosted_radar_acceptance.dart` is explicitly approval-gated and must only be used for an authorized hosted verification; its real forms create clearly labelled QA records and clean only records created by that run.
