# iPhone login parity — 13 December 2026

The user found Normal Login / Quick Login selection on the simulator but not on the installed physical-device app. Both used the current application source. The difference came from `QuickLoginConfig.enabled`, which required `kDebugMode`; installing a release build for standalone iPhone use removed the selector regardless of the requested Quick Login flag.

Added explicit opt-in for release demos through `KHIDMA_DEMO_BUILD=true`. Quick Login now requires `KHIDMA_QUICK_LOGIN_ENABLED=true` and either a debug build or an explicitly marked demo build. Ordinary non-demo releases retain the existing restriction. Accounts remain absent from the public list when Quick Login is disabled.

The user's ignored local `dart_defines.json` now includes the demo-build flag so later device rebuilds using the same local configuration retain the requested login modes. Its existing four configured demo accounts were preserved. Credentials were not printed or added to tracked files. Demo configuration is intended for this local FYP build and must not be used for public distribution without removing demo access.

Validation:

- Default configuration: **6 widget tests passed**.
- Local demo configuration: **12 widget/auth tests passed**.
- Tests verify Normal Login as the initial view, switching to all four Quick Login account chips, disabling unconfigured accounts, hiding the manual fields in Quick Login and preserving the email when switching back. Existing registration and authentication checks remain passing.
- Scoped analyzer: **no issues found**.
- Signed iOS release build succeeded with `--build-number=2` and the local defines.
- Generated iOS build inputs were checked without revealing credentials: demo enabled, Quick Login enabled, four accounts configured.
- App bundle ID/build metadata and deep/strict codesign verification passed.
- Installed **1.0.0 (2)** over the existing app using the already verified wireless connection, without uninstalling or clearing data.
- CoreDevice launch succeeded and installed-app metadata confirmed bundle version **2**.

The icon label remains `Fyptest` from the existing iOS configuration. This change does not introduce OTA updates, dependencies, server changes, auth bypasses or role changes. Quick Login continues to call the existing real authentication flow.
