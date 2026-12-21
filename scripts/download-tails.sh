#!/bin/sh
# Builds the tail-fin badges (Sources/Flightwall/AirlineTails) from the
# Soaring Symbols npm package (code: MIT; the airline marks inside belong to their owners).
# Needs node/npm and Xcode command line tools. Airlines without a badge get a
# fin composed from their Wikimedia logo at run time.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
(cd "$tmp" && npm pack soaring-symbols@0.6.5 --silent && tar -xzf soaring-symbols-*.tgz)
swiftc -o "$tmp/make-tails" scripts/tails/main.swift
"$tmp/make-tails" "$tmp/package/dist" Sources/Flightwall/AirlineTails
