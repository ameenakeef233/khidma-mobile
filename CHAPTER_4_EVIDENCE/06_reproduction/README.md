# Reproduction and safety notes

This folder contains evidence-only harnesses, not KHIDMA application changes. Native Dart harnesses are delivered as `.dart.txt` so they do not add analyzer findings to the application workspace. `native_harness_file_map.json` maps the original executed target names to these byte-identical text files. Restore all five `.dart` names only in a disposable reproduction copy before using the logged native build commands. The session used the exact source revisions recorded in the report. No command here deploys or pushes code. Review environment paths before rerunning: scripts intentionally refuse arbitrary database names/paths or retain previous output.

## Standard fresh checks

Run from the mobile repository:

```sh
/Users/macbook/Developer/flutter/bin/flutter analyze --machine
/Users/macbook/Developer/flutter/bin/flutter test --machine
node --test test/server/*.mjs
node --test CHAPTER_4_EVIDENCE/06_reproduction/edge_tests_node_adapter.mjs
```

The existing server tests and Node adapter use test doubles. The adapter runs unchanged Deno-style handler tests under Node; it does not emulate a deployed Deno/Edge environment. Source-contract tests only inspect the stated contract.

For Laravel, use the supplied `run_capture.py --admin` wrapper, which forces SQLite memory, array mail/cache/session, sync test queue and no broadcast connection, bypassing production cached config. Example:

```sh
python3 CHAPTER_4_EVIDENCE/06_reproduction/run_capture.py --id laravel_tests_NEW --admin --cwd /Users/macbook/Developer/admin -- vendor/bin/phpunit --log-junit /private/tmp/chapter4-new-junit.xml
```

Do not run `artisan migrate`, seeders or arbitrary test scripts against the existing production `.env`. Do not clear or replace the user's environment/configuration as part of evidence collection.

## Schema capture and isolated database

`capture_schema.php` uses existing Laravel connection configuration only in memory and a read-only transaction/`pg_dump --schema-only`. Its outputs contain schema metadata/ACLs, no business/Auth rows. Do not extend it to export keys, passwords, Vault data or user records. `--storage` captures Storage metadata/policies only.

The session created PostgreSQL17.11 cluster `/private/tmp/khidma-chapter4/pgdata`, owner `postgres`, Unix socket `/private/tmp/khidma-chapter4/socket`, port55460, `listen_addresses=''`, private socket permissions. Reproduction requires a new disposable cluster with matching guards or consistently updated guard paths; never point these scripts at the hosted backend.

`bootstrap_current_schema.sql`, `complete_auth_fixture.sql` and `complete_storage_fixture.sql` restore the schema, local Auth helper/table fixture and actual Storage metadata policies. Auth fixture helpers accept `qa.uid` / `qa.role` solely for SQL tests. They are not production migrations. The local metadata table is not a hosted Auth engine; Storage metadata is not a binary Storage service.

`run_sql_suites.py` copies original tests/migrations/deployment data to private temporary storage and records only environment-guard adaptations. It refuses to overwrite its existing copy. Each current-schema suite gets its own template clone; historical fixture suites create their own miniature schema. `retest_sql_fixtures.py` records dependency retests. `run_concurrency.py` preserves initial executions; `retest_concurrency.py` supplies required database arguments/environment to four initial blocked scripts. The actual original source hashes and patches are retained. Remaining failures must be fixed in a later approved task rather than weakening assertions.

`security_current_schema.sql` is intentionally expected to fail if the anonymous profile escalation remains possible. It writes only synthetic rows inside a guarded, local transaction; disconnect on the deliberate failure rolls it back.

## Native/app/admin harnesses

`configure_local.py` generates fresh random local-only JWT signing material, QA session tokens and Dart definitions in `/private/tmp/khidma-chapter4`, with restricted file permissions. These private generated values are deliberately not included. Existing production privileged keys were never exported. `postgrest_tool_provenance.json` records the official tool artifact/digest used.

`seed_app.sql` creates six fictitious mobile users, public-campus locations, groups/chats, service fixtures, mock SOS/report rows, synthetic ledger and pending withdrawal. Some downstream screenshots require an explicitly synthetic paid fixture; this is not callback or real payment proof. Do not rerun the seed on a nonempty database: IDs are intentionally fixed for traceability.

PostgREST ran on `127.0.0.1:55461`. `local_gateway.py` ran on `127.0.0.1:55462`; business writes went only to local PostgREST. Session/user metadata and image signing are fixture adapters. Auth registration/login/OAuth, Storage uploads, real payment, email and unapproved functions are blocked. Only read-only map/location functions may be relayed to the configured existing provider. No local Realtime daemon was installed.

Native build commands and results are in each `02_tests/native_*_build*/execution.json`. `native_acceptance.dart` captures screen/data smoke checks and group form/SOS safe actions. `service_integration.dart` exercises actual native services against the current local SQL/REST. `native_ui_actions.dart` tests validation, tabs, theme, search and keyboard. `chat_ui_retry.dart` records the corrected composer frame wait, actual chat handover acceptance and marketplace context. Build errors caused by harness-only missing parameters/enum syntax are retained and must not be presented as application build failures.

`gps_native.dart` runs actual driver/passenger pages; `observe_gps.py` injects three public-campus simulator positions and independently reads the local database. The first already-matching coordinate is a baseline, not update latency. No physical accuracy measurement is inferred.

The Laravel QA launcher `admin_qa_server.php` forces the local PostgreSQL connection and test environment, with mail disabled. `setup_admin_qa.py` creates two fictitious Laravel users; generated credentials remain private. The browser uses a separate owned Playwright context and real CSRF/session requests. It never uses the user's browser profile. `admin_*_browser.mjs` covers pages, CRUD and shared-data approval. It records no real payout.

## Deliverable generation

`assemble_results.py` derives latest scoped counts while retaining every raw attempt. `technical_evidence_views.py` / `capture_technical_views.mjs` render actual records/logs into explicitly labeled browser evidence views; they are not faked Terminal or hosted Supabase screenshots. `build_diagrams.py` / `render_diagrams.mjs` generate source-derived diagrams using Graphviz WASM in private temporary tooling. `curate_figures.py` explicitly selects valid captures and produces labeled proportional montages without retouching UI contents.

The report and atlas are generated by `build_documents.py`. They retain partial/blocked captions. Do not remove those limits to imply full acceptance. After testing, stop only the services created for this QA session; do not disturb other clusters or the physical iPhone.
