# Community ratings, feedback and follows

Current chat rules are documented in [One chat per person with service context](PERSON_CHAT_CONTEXTS_2026-12-19.md). Personal chat does not require Follow. Group invitations require mutual follows. Community shows one conversation per person with actual messages, plus joined groups; service context belongs to messages within that conversation.

## Previous Follow-only release (18)

Release 18 introduced **Follow only** through `20261218000000_follow_only_community.sql`. Connect and its accept/decline flow have been removed from the app and disabled in the mutation RPC. At that release, following someone authorized starting a personal chat, sending group invitations and sharing content privately; those gates are superseded above. Recipients can reply without following back; joining a group still requires accepting its invitation. Existing chat history remains accessible to its participants unless blocked, and private shares retain their named-recipient, expiry and revoke rules. Service chats retain their existing booking/order permissions.

Accepted legacy contacts were preserved as mutual follows (two missing follow edges were added). No legacy requests were accepted. A fresh public-schema backup restored with all 48 table fingerprints matching before migration tests. After deployment, the other 47 tables and existing follow rows were unchanged, and unrelated functions, table grants, policies and triggers were preserved. Validation: 35 isolated SQL authorization/privacy checks, 81 Flutter regression checks and six service checks with Community enabled passed. Private deployment and restore evidence is under `/private/tmp/khidma-follow-only-release`.

The original release report below predates this Follow-only update.

Review-attention behavior is superseded by `COMMUNITY_PROFILES_OPTIONAL_REVIEWS_2026-12-14.md`: reviews are optional and no longer generate pending badges.

Two-way 1–5 star reviews with optional feedback (300 characters) now cover completed solo trips, carpool passenger bookings, deliveries, and Marketplace purchases. The server resolves the other participant and their role. Self-reviews, outsiders, cancelled/unfinished dealings, direct client review writes and conflicting duplicate submissions are rejected. Identical retries return the original review.

Marketplace payment is separate from completion: buyers confirm receipt for paid meetup/COD purchases; delivery purchases require their linked delivery to complete. Legacy orders with a delivery reference follow the same rule even without a deal-method label.

Community contains public profile reputation, role-specific ratings, paginated reviews, followers/following lists, Discover people, pending review/receipt actions, and available carpool/listing activity from followed people. Following does not grant messaging or private-trip access; existing Connect, Circle and block permissions remain. Blocking removes follows in both directions. Public review projections exclude source order/trip IDs; raw review references are participant-only.

Recommendations use a confidence-adjusted star score `(sum(stars) + 20) / (count + 5)` for reviewed accounts, then review count. Following and real follower counts break reputation ties. Driver/passenger, runner/customer and seller/buyer reputations remain contextual in service discovery. Destination eligibility still comes first; explicit Marketplace price/newest sorting remains available. No automatic assignment or fare rules change.

## Backend

- `20261214030000_social_reputation.sql`
- `20261214040000_social_network_discovery.sql`

Both deployed to the existing verified KHIDMA Supabase project. Private evidence is under `/private/tmp/khidma-social-release-20261214`. Fresh backups were restored successfully into isolated TCP-disabled PostgreSQL databases; all 46 preexisting table fingerprints matched before the first migration, and all 48 matched before the follow-up. Existing data and unrelated functions, policies, grants and triggers were preserved. No synthetic ratings, follows, bookings or payments were inserted into the live project.

## Validation

- 44 SQL eligibility, privacy, two-way rating, follow/block, feed, receipt and ranking checks passed on restored data.
- Four concurrent review retries produced one review; four concurrent follows produced one follow and one notification each.
- 10 enabled-feature Flutter service/widget checks passed, including retry preservation, explicit receipt consent, follower updates, small-screen large-text layouts and recommendation ordering.
- 69 affected navigation/discovery/Marketplace/chat regression checks passed; final focused job/notification/chat suite also passed (26 tests; one flag-specific test is run separately with the feature enabled).
- Live authenticated REST reads for six social RPCs passed; self-follow, unavailable review and anonymous access were rejected without creating social records.
- Flutter analysis has no errors; warning/info diagnostics remain, including style suggestions.

iPhone release `1.0.0 (11)` installed, verified against device metadata, and launched successfully. The first wireless connection reset; retry using the paired hardware identifier succeeded. Final installation evidence and device metadata are recorded in the private release folder.
