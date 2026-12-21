#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
cp scripts/icon/main.swift "$tmp/main.swift"
swiftc -o "$tmp/make-icon" "$tmp/main.swift" Sources/Flightwall/LucidePlane.swift
"$tmp/make-icon" "$1"
rm -rf "$tmp"
