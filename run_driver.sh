#!/bin/bash
# xcrun simctl location D28F4CFE-9A88-4533-8C3A-DF9947776120 set 2.4988,102.8630
xcrun simctl location D28F4CFE-9A88-4533-8C3A-DF9947776120 set 2.5100,102.8630
flutter run -d D28F4CFE-9A88-4533-8C3A-DF9947776120 --dart-define-from-file=dart_defines.json