# Google login and important email

This document covers Google sign-in, primary account emails and important
email notification delivery.

## Application behavior

- Login has **Continue with Google**. Existing accounts can use **Profile →
  Account & notifications → Link Google account** while signed in. Linking adds
  an identity to the current account; it does not copy or merge profiles.
- Existing profiles and roles are preserved. New Google users receive a student
  profile using their Google name and photo.
- Linking Google makes its verified email the account's single primary email,
  including email/password sign-in, the profile card and notification destination.
  Existing accounts without Google keep their original email. Passwords, user IDs,
  names, photos, roles, chats and bookings are preserved. The email field is managed
  by Google after linking. Existing verified Google links have been synchronized.
- `sync-google-email` validates the caller with Supabase Auth, derives the target
  email from the caller's verified Google identity and uses the server-only Auth
  admin API. It never accepts a target user or email from the client and never
  merges accounts on email conflicts. The app refreshes its session after a change
  and retries failed synchronization from Account & notifications or session
  bootstrap. The existing confirmed-email trigger keeps `profiles.email` aligned.
- The Supabase SDK handles the authorization and callback. The app does not
  contain a Google client secret or request Gmail access.
- Email settings are stored on the server: a master switch and booking/order,
  payment, carpool reminder and driver application switches. The destination is
  the verified account email shown in Settings. In-app notifications remain
  separate. Sign-in and password-reset emails are unaffected.

## Google activation

The owner has configured Google consent, a Web application OAuth client, the
Supabase Google provider, manual identity linking and the app redirect allowlist.
Google sign-in is now enabled in the app. The live authorization routes for login
and linking are checked separately from the user-confirmed Google consent flow.
Keep these settings when configuring another environment:

| Setting | Value |
| --- | --- |
| App name | KHIDMA |
| Client name | KHIDMA Mobile |
| Authorized redirect URI | `https://hxrhegbxpigijevoxydj.supabase.co/auth/v1/callback` |
| Data access | Basic identity only: openid, email, profile |
| App callback allowlist | `khidma://auth/callback` |

Store the Web client ID and secret in **Supabase Authentication → Sign In /
Providers → Google**, never in the Flutter app or repository. Enable manual
identity linking in Supabase. Add the callback URL to the existing redirect
allowlist without replacing other entries. Keep existing email/password login.

After configuring the provider for a new environment, enable
`khidma_private.communication_config.google_ready` for real-device login and
existing-account linking checks; disable it again if either check fails. Before activation,
the Google button gives a setup message and existing login remains available.
For this environment the provider preflight passed and the flag is enabled.
A verified Google identity is now linked to an existing account. Its primary
email and profile copy have been synchronized, with unlinked legacy accounts and
existing profile details verified unchanged. Do not treat the authorization URL
check or the mocked Flutter tests as a completed real-user login after logout;
the owner still needs to confirm that final step on the iPhone.

## Email activation

The owner has chosen Gmail as the notification sender for the FYP. The worker
supports Gmail SMTP over verified TLS on port 465, with Nodemailer pinned to
11.1.0. The SMTP username is the sender: mail always uses `KHIDMA <username>`.
It cannot substitute another From address. The provider is selected explicitly;
a Gmail error never silently switches to Resend.

Delivery is enabled only after the Gmail App Password has been saved in
Supabase Secrets and the private readiness check and delivery test succeed.
App Passwords require Google 2-Step Verification. The owner enters that password
directly into Supabase; it never belongs in chat, Flutter, Git or command logs.
The Google login used by app users requests only identity information and does
not grant Gmail sending permission. The sender account is independent of users'
linked recipient accounts. No domain purchase is needed for this Gmail setup.

Required Supabase Edge Function secrets:

| Name | Purpose |
| --- | --- |
| `KHIDMA_EMAIL_PROVIDER` | `gmail` for this setup; `resend` is also supported |
| `KHIDMA_SMTP_USER` | The Gmail account authorized to send KHIDMA notifications |
| `KHIDMA_SMTP_PASSWORD` | Its Google App Password, entered directly in Supabase Secrets |
| `KHIDMA_EMAIL_WORKER_KEY` | Private random worker credential, also stored in Vault as `khidma_email_worker_key` |

The optional Resend transport instead requires `RESEND_API_KEY` and
`KHIDMA_EMAIL_FROM` on a verified domain owned by the project. Do not use a
personal Gmail From address with Resend.

The scheduler runs once a minute and exits without making a request while
`email_ready` is false. Migration `20270101000000` switches dispatch to the
server's synchronous `http` extension in its dedicated cron session. The worker
credential stays in Vault and is used only for the direct HTTPS request; it is
never placed in `pg_net`'s HTTP request queue. An advisory lock avoids overlapping
scheduler requests and the worker's existing leased jobs handle delivery retries.
The worker's private GET readiness check verifies Gmail SMTP authentication
(or the Resend domain) without sending mail. After sender verification, an explicitly
authorized test to the owner's address and review of the settings, enable
`email_ready`.

The old endpoint accepting arbitrary `to`, `subject` and `html` has been replaced.
Only server-generated service events can enter the queue. App users cannot read
the queue, choose a recipient or dispatch mail. Queued mail is checked against
current preferences and the verified account email before dispatch. Retries use
leased jobs and expire within 23 hours. Resend uses a stable provider idempotency
key. Gmail uses a stable Message-ID for correlation, but SMTP cannot guarantee
exactly-once delivery if a connection fails after the server accepts the message.
Authentication errors retry without logging credentials or falling back to
another provider; permanent recipient rejections fail the leased job.

The worker sends only short event summaries, without chat bodies, exact
locations or payment credentials. It covers service confirmation, cancellation,
completion, recorded payments, driver application decisions and carpool
reminders within 30 minutes of departure. It does not replay old events when
email delivery is first enabled.

## Verification

- Flutter: `test/google_email_settings_test.dart`, `test/auth_service_test.dart`.
- Worker: `node --test test/server/notification_email_worker_test.mjs
  test/server/gmail_email_transport_test.mjs` (Node 26).
- Single-email behavior: `test/google_primary_email_test.dart` and
  `node --test test/server/google_email_sync_test.mjs`.
- Database: `test/sql/email_notification_preferences.sql` requires the isolated,
  socket-only `khidma_group_photo_qa` database; its guard rejects other databases.
  Fixtures roll back and never send email.
- Apply migrations `20261229000000`, `20261230000000` and `20270101000000`
  once, in order. The last replaces the former guarded `pg_net` dispatch and
  needs the supported `http` extension. Actual sending stays disabled until
  the sender is configured and tested.

## Login, registration and testing access

Login and registration share the responsive KHIDMA auth layout and offer Google
or email/password. Validation appears at the relevant field; server failures keep
the user's input and allow retry. Email verification stays visible on its own
confirmation screen until the user returns to sign in. Google callbacks are
handled only by the active route and cannot duplicate a password submission.

Demo account selection lives on the separate **Testing access** page. It remains
available only when `KHIDMA_QUICK_LOGIN_ENABLED=true` and the build is debug or
explicitly marked `KHIDMA_DEMO_BUILD=true`. It uses ordinary password sign-in.
The password is unchanged after Google linking; the configured email must follow
the account's new primary email.

Local ignored `dart_defines.json` now stores a stable `*_USER_ID` for each demo
account. In demo builds, successful Google email synchronization remembers the
email against that ID on the device, so quick login can follow a link performed
on that installation. It does not store an additional password or alter account
access. For a link performed on another device, synchronize the local build
configuration before rebuilding:

```sh
php tools/sync_demo_emails.php
```

The helper uses the sibling admin project's existing database connection (or
`KHIDMA_ADMIN_PATH`), reads account emails by stable ID and updates only the local
ignored configuration. It never selects an account by display name, changes a
password or changes hosted accounts. Missing IDs can initially be resolved by an
unchanged email; stale unresolved entries require explicitly seeding the correct
user ID locally.

The bundled Google sign-in mark comes from Google's official
`https://developers.google.com/static/identity/images/g-logo.png` asset. No new
Flutter dependency is needed.

Official configuration references: [Supabase Google sign-in](https://supabase.com/docs/guides/auth/social-sign-in/auth-google),
[identity linking](https://supabase.com/docs/guides/auth/auth-identity-linking),
[scheduled functions](https://supabase.com/docs/guides/functions/schedule-functions).
