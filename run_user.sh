#!/bin/bash
xcrun simctl location 9078722F-90ED-425B-8360-26696240B417 set 2.4988,102.8630
flutter run -d 9078722F-90ED-425B-8360-26696240B417 --dart-define-from-file=dart_defines.json