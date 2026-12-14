#!/bin/bash
# Copies the website and portal into the phone apps. Run it before you build them.
set -e
cd "$(dirname "$0")"; FROM="${1:-../northlane}"
for to in ios/site android/app/src/main/assets/site; do
  rm -rf "$to"; mkdir -p "$to/portal"
  cp "$FROM/index.html" "$to/"; cp -R "$FROM/img" "$to/"
  cp "$FROM/portal/index.html" "$FROM/portal/manifest.webmanifest" "$to/portal/"; cp -R "$FROM/portal/img" "$FROM/portal/icons" "$to/portal/"
done
echo "The site is in both phone apps."
