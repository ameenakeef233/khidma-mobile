# Community profiles and optional reviews

Supersedes the review-attention behavior in `SOCIAL_REPUTATION_2026-12-14.md`.

Driver and seller names now share an inline star rating and a direct Community-profile action on carpool discovery, departure, active-trip, Marketplace and Home listing cards. Profile taps are separate from ride/product detail actions. Accounts without reviews display “New”. Contextual driver/seller ratings remain distinct.

Community uses consistent rounded surfaces and warm headers across network, profile, directory, Circles, invitations, travel plans, inbox and conversations. Circle management is grouped under its own settings section. Followers and following counts remain actionable. The Following tab opens first; Reviews is a separate optional tab, with “Not now” dismissal and no outstanding-review counter.

`20261214050000_optional_reviews_attention.sql` changes only `social_attention_count()`. Completed transactions and unsubmitted feedback never contribute to that badge. It counts actual unexpired incoming Circle invitations and pending connection requests. Payment badges and received notifications retain their existing behavior. Review eligibility and existing submitted reviews are unchanged.

The migration was deployed after a fresh private backup, a successful isolated restore and matching fingerprints for all 48 public tables. All data and unrelated functions, table grants, policies and triggers were preserved. Evidence: `/private/tmp/khidma-community12-release`.

Validation includes 45 SQL checks on restored data, live REST comparison of badge counts with actual incoming requests, enabled-feature card/profile/optional-review tests, affected Community/navigation/discovery/chat suites, and iPhone-sized previews of network, profile and Circle screens. Normal and enlarged text layouts and independent profile/detail taps are covered. Analysis reports no errors; existing warning/info diagnostics remain.

iPhone release `1.0.0 (12)` installed and verified against device metadata. Final installation evidence is recorded in the private release folder. All 18 enabled-feature checks passed, including the contextual activity-rating service test.
