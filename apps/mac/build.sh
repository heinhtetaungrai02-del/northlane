#!/bin/bash
# Builds apps/mac/Northlane.app from the files in northlane/
set -e
cd "$(dirname "$0")"; T=$(mktemp -d); A="$T/Northlane.app/Contents"
mkdir -p "$A/MacOS" "$A/Resources/site" "$T/i.iconset"
rsync -a --exclude '_*' ../../northlane/ "$A/Resources/site/"
for a in arm64 x86_64; do swiftc -O -target $a-apple-macos12.3 main.swift -o "$T/$a"; done
lipo -create "$T/arm64" "$T/x86_64" -output "$A/MacOS/Northlane"
swiftc icon.swift -o "$T/icon" && "$T/icon" "$T/i.iconset" && iconutil -c icns "$T/i.iconset" -o "$A/Resources/AppIcon.icns"
cat > "$A/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleName</key><string>Northlane</string><key>CFBundleDisplayName</key><string>Northlane</string><key>CFBundleIdentifier</key><string>com.northlanejobs.mac</string>
<key>CFBundleExecutable</key><string>Northlane</string><key>CFBundleIconFile</key><string>AppIcon</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.2</string><key>CFBundleVersion</key><string>2</string><key>LSMinimumSystemVersion</key><string>12.3</string>
<key>LSApplicationCategoryType</key><string>public.app-category.business</string><key>NSHighResolutionCapable</key><true/></dict></plist>
P
codesign --force --sign - "$T/Northlane.app"
rm -rf Northlane.app; ditto "$T/Northlane.app" Northlane.app; rm -rf "$T"; echo "Built Northlane.app"
