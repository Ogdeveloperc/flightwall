#!/bin/sh
# Builds the app and wraps it in a DMG and a ZIP under .build/dist.
# The app is ad-hoc signed. Opening it on another Mac needs right-click > Open
# once, unless it is signed and notarized with an Apple Developer ID.
set -eu
cd "$(dirname "$0")/.."
app=$(./scripts/build-app.sh "$@" | tail -1)
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
dist="$PWD/.build/dist"
rm -rf "$dist"
mkdir -p "$dist/dmg"
ditto "$app" "$dist/dmg/Flightwall.app"
ln -s /Applications "$dist/dmg/Applications"
hdiutil create -quiet -volname Flightwall -srcfolder "$dist/dmg" -ov -format UDZO "$dist/Flightwall-$version.dmg"
ditto -c -k --keepParent "$app" "$dist/Flightwall-$version.zip"
rm -rf "$dist/dmg"
ls -lh "$dist"
