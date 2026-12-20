# Marketplace and conversation photos

The app was sending `marketplace_listings.image_urls` before the corresponding
hosted migration had been applied. The hosted column was confirmed absent.
The pending `20261222000000_listing_photos_seen_attention.sql` migration is now
applied, including the gallery backfill from the existing cover image.

`20261223000000_all_conversation_photos.sql` adds photo messages to ordinary
personal chats and Circles. Existing Solo Ride, Carpool, Delivery and Marketplace
photos retain their service context and appear in the same personal thread.
Ordinary and group photos use a private storage bucket, participant checks and
temporary access URLs. Membership is required for group photo access; following
is not required for personal messages.

The composer always offers photos, previews the attachment and accepts an optional
caption. Sending uses inline progress and preserves failed drafts and attachments.
Retries retain their message ID and reuse completed uploads. Consecutive messages
about the same service share a highlight. Private photo URLs are fetched in one
batch per page and cached; an unavailable photo does not hide the conversation.

Validation:

- Full Flutter suite: 398 passed, one skipped.
- Final chat regressions after batching photo access: 19 passed.
- Database checks: 23 photo/gallery checks and 90 existing personal-chat/handover
  checks passed in a disposable local PostgreSQL database with TCP disabled.
- The exact deployment transaction was rehearsed locally before deployment.
- A private public-schema/data backup was taken before the hosted transaction.
  In-transaction fingerprints confirmed existing business data in all 49 original
  public tables and all existing storage objects were preserved. Only the new
  photo fields and intended gallery backfill were excluded from comparison.
- Authenticated empty read-only REST probes returned HTTP 200 for both the
  listing-gallery column and the conversation-photo column after schema reload.
- Analysis of changed code has no errors or warnings; five existing style
  information messages remain elsewhere in the conversation page.

Private operational evidence is in `/private/tmp/khidma-listing-chat-fix/`.
No hosted test listings or chat messages were created. Mobile delivery uses a
standalone iOS release build; automatic debug relaunch remains stopped.
