# UI simplification and profile email editing — build 14

Follow-up to build 13. AppBar titles are centered, including Marketplace, Community and Explore. Page-level persona buttons are removed; the Profile card and long-press on the Profile navigation tab remain. The Home avatar opens Profile. Generic marketing/intro cards are removed from Transport, Community, inbox, social activity and Marketplace browsing, forms, wishlist, purchases and seller inventory. Functional navigation and actual resource information remain available.

Own Profile combines avatar, name, active email, followers/following and an edit button in one card. Separate reputation and recent-feedback sections are removed. Both follower totals still open their lists. The editor saves name and email together, preserves input on failure and displays pending email confirmation separately from the active address. Public profiles and feedback remain accessible through the account menu.

Listing details use flat sections for price, seller, description, location and handover, preserving the payment notice, seller management, buyer actions and chat. No purchase, pricing or trip lifecycle changes were introduced.

Email changes use authenticated Supabase Auth `updateUser`; only the display name is written directly to `profiles`. The service checks the current Auth user and avoids repeating an already pending email request. New migration `20261214060000_confirmed_profile_email.sql` copies an active Auth email change into the matching profile. The trigger is not callable by anonymous or authenticated clients. It was tested on an isolated restore of a fresh private backup before deployment. All 48 public-table fingerprints and existing public functions, grants, policies and triggers were unchanged after rollout. No live email-change request was sent during verification.

Validation:

- 34 feature-enabled checks passed across profile/Marketplace, rating cards, social service and reputation tests.
- 10 email service checks passed: validation, name-only saves, pending/immediate Auth changes, pending retries, Auth rejection, missing/failed profile saves and account changes.
- Seven shared-navigation checks passed after updating expectations for intentionally removed slogans. Community, persona switching/hold and six responsive Transport-option checks also passed.
- Eight isolated SQL checks passed for pending versus active email, name preservation, unrelated accounts, unchanged/null addresses and trigger privileges/context.
- Four screens rendered and inspected at 390 × 844; narrow-display tests include enlarged text and Marketplace order-panel keyboard space.
- Final static analysis: zero errors; existing repository warnings/info remain (131 findings). Scoped whitespace check passed.
- Signed iOS release built with the existing release feature flags; bundle `com.akiff.Khidma`, version `1.0.0`, build `14`. Signature verified, installed on the connected iPhone 13, installed metadata verified as build 14, and launch succeeded.

Private deployment, restore, device and preview evidence is under `/private/tmp/khidma-simplify14-release`; no credentials or database backup contents are committed. Email delivery and the real inbox-confirmation journey were not exercised; automated checks mock Auth responses and the isolated SQL suite tests only synchronization after Auth changes its active email.
