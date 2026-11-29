# Migration status

All eight local SQL migrations require read-only reconciliation with hosted history. No live deployment performed or authorized. Do not run blanket db push. Historical lifecycle manual deployment remains unverified.

New local migration 20261129000000_marketplace_delivery_quote.sql: NOT DEPLOYED, NOT TESTED. Replaces six-argument RPC with seven-argument expected-price contract; coordinated client rollout required. Distance remains caller-supplied; provider-derived distance validation remains payment/backend work.

2026-11-29: callback source hardening and mobile guards are local-only changes. The Marketplace quote migration remains staged but undeployed; Edge Function local serving was unavailable because Docker/Podman is not installed. No hosted schema, function, or financial state was changed.
