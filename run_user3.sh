#!/bin/bash
xcrun simctl location 8A6671AA-7B01-4CED-9AD2-478EC84EE298 set 2.4988,102.8630
flutter run -d 8A6671AA-7B01-4CED-9AD2-478EC84EE298 --dart-define-from-file=dart_defines.json