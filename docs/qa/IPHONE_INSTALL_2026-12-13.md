> **Login parity update:** release demo build **1.0.0 (2)** was installed wirelessly on 13 December 2026 to restore the requested Normal/Quick Login selector. See [the login parity report](IPHONE_LOGIN_PARITY_2026-12-13.md).

# Physical iPhone installation — 13 December 2026

Installed the current KHIDMA release on the user's paired iPhone 13, using the existing bundle ID `com.akiff.Khidma`, signing team and app configuration. The iOS icon label remains `Fyptest` from the existing Info.plist; this is the KHIDMA application. No app data was cleared.

The first signed build failed because Xcode had no account and no current provisioning profile. The embedded historical development profile expired on 25 November 2026. An unsigned arm64 release was compiled while the user completed account setup. The user then signed in to Xcode, enabled Developer Mode and explicitly trusted the developer on the phone.

The subsequent signed release build succeeded with:

`flutter build ios --release --no-pub --dart-define-from-file=dart_defines.json`

Verification:

- Deep/strict codesign verification passed.
- Fresh development profile contains the target device and correct application identifier.
- Profile expires **20 December 2026 at 05:56:41 UTC / 13:56:41 Asia/Kuala_Lumpur**.
- CoreDevice installation returned success.
- After user trust, CoreDevice launch returned success.
- The app process remained running without a debugger attached.
- The user unplugged USB and confirmed Mac/iPhone were on the same Wi-Fi. CoreDevice still connected and a wireless process query confirmed the same KHIDMA process remained running.

The installed release works independently of the Mac, subject to its development-profile expiry and internet access for backend features. Wireless development deployment is verified on the same network. This does not enable automatic source-code updates or remote deployment from arbitrary networks.

The user asked about automatic updates from anywhere. Explained that Flutter hot reload applies to debug sessions connected to the development Mac. TestFlight can deliver newly uploaded builds with automatic updates and requires Apple Developer Program distribution access; individual builds expire after 90 days. An OTA service such as Shorebird can deliver supported Dart changes after publishing a patch and restarting the app; native changes/assets require a new release. Neither TestFlight publishing nor an OTA integration was configured or purchased in this task.

No source, dependency, app identifier, platform configuration, server schema, live job or account data was changed. The user-owned `run_iphone.sh` remains unchanged.

References:

- https://developer.apple.com/help/account/basics/about-your-developer-account
- https://help.apple.com/xcode/mac/current/en.lproj/dev3e2f4ee6d.html
- https://docs.flutter.dev/tools/hot-reload
- https://testflight.apple.com/
- https://docs.shorebird.dev/code-push/update-strategies/
- https://docs.shorebird.dev/code-push/faq/
