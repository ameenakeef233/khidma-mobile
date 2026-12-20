# One chat per person with service context

This supersedes the Follow-to-chat rules in the previous release. Anyone can start a personal chat without following. Group invitations require both people to follow each other; the recipient still accepts an invitation before joining. Follow remains the only relationship control. Notifications remain separate from Community.

Community now lists joined groups, including empty groups, and personal conversations that have actual messages. Following someone, creating a booking/order or merely opening its chat does not create an empty personal conversation. Each person appears once, with their latest message and combined unread count across normal chat, Solo, Carpool, Delivery and Marketplace.

All service entry points resolve the authorized participant on the server and open that same personal thread. New messages sent from a service entry carry its service type, booking/order reference and route/item. Opening the person from Community or Profile starts with a normal composer, even if the history contains service messages. The composer context can be cleared, and historical context cards can select that service explicitly. Context cards open booking details or the existing Marketplace order/receipt/review controls. Service photos and older history remain available.

The migration reads existing message tables without copying, deleting or rewriting their rows. Timestamp/source/id cursors distinguish messages across source tables. Accepted handoff history resolves the driver who participated when a service message was sent; replacement drivers do not inherit the previous driver's personal conversation in the unified thread. Every service send revalidates and locks the current assignment and checks the intended peer. Existing message-table insert/select policies remain in force. Blocks, named private-share recipients, expiry and revocation continue to apply.

## Validation

- Fresh public-schema backup restored into an isolated TCP-disabled database; all 48 table fingerprints matched before migration.
- 51 SQL checks passed for no-follow messaging, mutual invitations, empty conversations, unified history, source context, retry conflicts, unread counts, private sharing, outsiders, blocks, driver reassignment and timestamp/source pagination. Test fixtures were rolled back locally; none were inserted in the live app.
- 80 related Flutter regression tests passed; one flag-specific test was skipped in that run. A separate enabled-feature run passed 17 tests. The final enabled chat/profile/service suite passed 25 tests.
- Full Flutter analysis had no errors; existing warning/style diagnostics remain. Scoped analysis of the new chat components passed without issues.
- Release 19 built, signature verified, installed on the paired iPhone and launched successfully. Device metadata confirms version `1.0.0`, bundle version `19`. Two initial wireless tunnel attempts failed; installation succeeded after the user unlocked the phone.

Candidate: `supabase/migrations/20261219000000_person_chat_contexts.sql`.
Private backup and release evidence: `/private/tmp/khidma-person-chat-release`.

## Live deployment

`20261219000000_person_chat_contexts.sql` deployed successfully. Before/after fingerprints confirm all 48 public tables are unchanged. Existing policies, table grants, triggers and unrelated functions are unchanged. Authenticated REST reads for three configured demo accounts confirmed distinct person rows, nonempty histories and the mutual-follow projection. Anonymous API access is denied. No public test records or messages were written.
