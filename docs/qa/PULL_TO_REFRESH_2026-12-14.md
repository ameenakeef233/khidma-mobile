# Pull-to-refresh on data pages — iPhone build 15

Pull-to-refresh now covers Home, Transport discovery, Driver Jobs, activity tabs, earnings tabs, Marketplace browsing/listing details/inventory/orders, notifications, Community/Circles, social feeds/follower lists, public resource details, private-share history, own Profile and the carpool passenger list. Existing wishlist and booking-chat inbox refresh gestures remain; short inbox lists are now always pullable. Static navigation pages, forms, chat composers and live maps keep their existing gestures; Radar already has an explicit refresh action and tracking/chat continue their live updates.

`PageRefresh` shares one indicator across each page's mounted data sections. `RefreshStreamBuilder` reconnects read subscriptions and waits for their first response, error or completion. Refresh does not recreate the whole page: search text, selected filters, tabs, draft controls and driver availability controls remain in place. Nested vertical notifications are accepted so refresh works below horizontal tab views. Empty/error/loading states get a scrollable viewport when full-page, while embedded states defer to the parent list. Timeouts offer recovery; obsolete stream responses cannot prematurely finish a newer refresh. Hidden sections skip pull reloads, and disposal finishes pending refresh waits.

The shared recoverable stream and Campus feed components participate automatically. Home active-service streams and departures obtain fresh read sources on pull; availability refresh only reads status. Profile reloads identity and confirmed email; earnings refreshes its current source. Marketplace order cards also re-read their listing information. Existing retry buttons remain available. No new package, backend migration, pricing, payment, job acceptance or transaction mutation was introduced.

Validation:

- Nine focused refresh checks pass: actual pulls on populated short, empty and error pages; waiting for all sections; stale-response isolation; retry recovery; leaving during refresh; timeout/late-response recovery; empty-stream recovery; hidden/nested sections.
- Four screen-level checks pass for Marketplace search preservation, Community, Profile and Earnings source filtering across both tabs.
- 60 affected existing checks passed for Home active services, profile/Marketplace, community, job discovery, earnings, social reputation, campus feeds and chat refresh.
- 56 additional navigation/job/transport/rating checks passed. Three Explore heading expectations left over from the prior removal of its intro were updated to assert its centered title; these passed in the final enabled-feature run.
- Final feature-enabled suite: 25 checks passed across profile/Marketplace, actual screen pulls and service experience.
- Final analyzer: zero errors; 131 repository warnings/info remain. Scoped whitespace check passed. Platform configuration, dependency files and lockfile unchanged.
- iOS release `com.akiff.Khidma` 1.0.0 build 15 built with the existing release feature flags. Signature verified; installed on the connected iPhone 13; installed app metadata confirms build 15; launch succeeded.

Device evidence: `/private/tmp/khidma-refresh15-release`. Test and build logs: `/tmp/khidma-refresh15-*.log`. Automated pulls use fixtures; no real purchase, withdrawal, job acceptance or notification mutation was submitted during verification.
