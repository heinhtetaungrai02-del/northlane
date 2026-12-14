#!/bin/bash
# Opens the app on a test iPhone as a visitor and takes pictures.
set -ex
mkdir -p shots; P=com.northlanejobs.app
(cd apps/ios && xcodebuild -quiet -project Northlane.xcodeproj -target Northlane -configuration Debug -sdk iphonesimulator CODE_SIGNING_ALLOWED=NO ARCHS=arm64 build)
D=$(xcrun simctl list devices available | grep -m1 "iPhone" | grep -oE '[0-9A-F-]{36}')
xcrun simctl boot "$D" || true; xcrun simctl bootstatus "$D" -b
xcrun simctl install "$D" apps/ios/build/Debug-iphonesimulator/Northlane.app
xcrun simctl launch "$D" $P; sleep 25; xcrun simctl io "$D" screenshot shots/iphone-jobs.png
xcrun simctl spawn "$D" launchctl list | grep $P
xcrun simctl terminate "$D" $P; xcrun simctl launch "$D" $P; sleep 8; xcrun simctl io "$D" screenshot shots/iphone-second-start.png
