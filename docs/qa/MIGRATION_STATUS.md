# Migration status

All eight local SQL migrations require read-only reconciliation with hosted history. No live deployment performed or authorized. Do not run blanket db push. Historical lifecycle manual deployment remains unverified.

New local migration 20261129000000_marketplace_delivery_quote.sql: NOT DEPLOYED, NOT TESTED. Replaces six-argument RPC with seven-argument expected-price contract; coordinated client rollout required. Distance remains caller-supplied; provider-derived distance validation remains payment/backend work.
