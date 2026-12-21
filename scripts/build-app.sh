#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
swift build "$@" -c release
bin_dir=$(swift build "$@" -c release --show-bin-path)
app_dir="$PWD/.build/Flightwall.app"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp scripts/Info.plist "$app_dir/Contents/Info.plist"
cp scripts/Flightwall.icns "$app_dir/Contents/Resources/Flightwall.icns"
ditto scripts/tr.lproj "$app_dir/Contents/Resources/tr.lproj"
cp ThirdPartyNotices.txt "$app_dir/Contents/Resources/ThirdPartyNotices.txt"
ditto "$bin_dir/Flightwall_Flightwall.bundle" "$app_dir/Contents/Resources/Flightwall_Flightwall.bundle"
cp "$bin_dir/Flightwall" "$app_dir/Contents/MacOS/Flightwall"
# Sparkle (auto-update) is a dynamic framework; the binary finds it through @executable_path/../Frameworks.
rm -rf "$app_dir/Contents/Frameworks"
mkdir -p "$app_dir/Contents/Frameworks"
ditto "$bin_dir/Sparkle.framework" "$app_dir/Contents/Frameworks/Sparkle.framework"
codesign --force --deep --sign - "$app_dir/Contents/Frameworks/Sparkle.framework"
codesign --force --sign - "$app_dir"
printf '%s\n' "$app_dir"
