#!/bin/bash
# Opens the app on a test phone as a visitor and takes pictures.
set -ex
mkdir -p shots; P=com.northlanejobs.app
adb install -r apps/android/app/build/outputs/apk/debug/app-debug.apk
adb logcat -c || true; adb shell am start -W -n $P/.MainActivity; sleep 25; adb exec-out screencap -p > shots/android-jobs.png
for p in applications employers; do adb shell am start -W -n $P/.MainActivity --es page $p; sleep 6; adb exec-out screencap -p > shots/android-$p.png; done
adb shell input keyevent 4; sleep 3; adb exec-out screencap -p > shots/android-back.png
adb logcat -d > shots/android-log.txt
adb shell pidof $P
! grep -E "AndroidRuntime: Process: $P" shots/android-log.txt
