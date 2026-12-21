#!/bin/sh
# Publishes a new version as a GitHub release that installed copies pick up through Sparkle.
#
# 1. Raise CFBundleShortVersionString and CFBundleVersion in scripts/Info.plist.
# 2. Run: ./scripts/release.sh "What changed, one or two lines"
#
# The zip is signed with the Sparkle EdDSA key stored in the login keychain (account "flightwall").
# The appcast points at this release, and the app reads it from .../releases/latest/download/appcast.xml.
set -eu
cd "$(dirname "$0")/.."
notes=${1:?usage: scripts/release.sh "release notes"}
./scripts/package.sh >/dev/null
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" scripts/Info.plist)
tag="v$version"
if gh release view "$tag" >/dev/null 2>&1; then
    echo "Release $tag already exists. Raise the version in scripts/Info.plist first." >&2
    exit 1
fi
staging="$PWD/.build/release"
rm -rf "$staging"
mkdir -p "$staging"
cp ".build/dist/Flightwall-$version.zip" "$staging/"
printf '%s\n' "$notes" > "$staging/Flightwall-$version.txt"
.build/artifacts/sparkle/Sparkle/bin/generate_appcast \
    --account flightwall \
    --download-url-prefix "https://github.com/Ogdeveloperc/flightwall/releases/download/$tag/" \
    --embed-release-notes \
    "$staging"
gh release create "$tag" "$staging/Flightwall-$version.zip" "$staging/appcast.xml" \
    --title "Flightwall $version" --notes "$notes"
echo "Published $tag"
