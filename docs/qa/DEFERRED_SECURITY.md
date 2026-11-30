# Deferred security

Advanced hardening deferred by user. Historical concerns: broad database grants/RLS, release quick-login credentials, role trust. Reconcile before any distribution. Basic authorization, callback authenticity and transaction integrity remain in functional scope. No secrets recorded here.

Final Phase 3 disposition: these historical security concerns were not included in the frozen functional completion scope. The current registration UI still allows a driver role selection; review role assignment at the backend before distributing the app beyond the controlled FYP test environment. No new hosted security migration was authorized in Phase 3. See `FINAL_REPORT.md` for the demonstration boundary and the separate signed-callback verification gap.
