# Own profile and Marketplace refresh

Own Profile now shows the account’s live rating, role-specific reputation, followers/following and the latest two feedback entries. Both follower counts open their lists; the public-profile action opens all feedback. Existing avatar/name editing, persona, activity, earnings, private shares, driver registration and account actions remain available. Marketplace shortcuts include listings/sales, purchases and wishlist. Reviews remain optional and create no pending badge.

Marketplace browsing now scrolls as one page with working search, category and sort controls, responsive product grids and direct seller-profile links. Create/edit forms group item details, handover and optional map visibility. Product details group photos, price, seller, description and payment/handover information. My Listings separates inventory and sales; listing options retain edit/delete confirmation. Wishlist and purchase/sales cards use consistent images, prices, status and navigation. Chat order information is collapsed by default and bounded when the keyboard is open.

No backend migration, dependency, pricing, payment or lifecycle change was needed. Existing meetup/COD/delivery restrictions and transaction confirmation methods are preserved.

Validation:

- 14 enabled-feature UI tests cover own reputation and feedback, follower navigation, search/sort, wishlist retry, sales/options, draft validation and all refreshed pages at 320 px with 1.8× text. Chat order details are checked with keyboard insets.
- The existing affected navigation/discovery/rating/Marketplace transaction suites passed (58 tests).
- Nine iPhone-sized screen previews were rendered and reviewed; preview fixtures were local-only and the temporary runner removed.
- Static analysis reports no errors or unused imports introduced by this change; warning/info suggestions remain in the project.

Release `1.0.0 (13)` installed, verified against device metadata, and launched on the paired iPhone. The final persona/chat/review regression suite also passed (20 tests). Private installation/build evidence is under `/private/tmp/khidma-profile-market13-release` and `/tmp/khidma-profile-market13-*.log`.
