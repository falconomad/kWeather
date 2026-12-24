#!/bin/bash
# Measures how smoothly the app draws, in many scenes, and prints one line of JSON for each. See kWeather/Measure.swift.
#
#   tools/measure.sh simulator <simulator id>      numbers from a simulator say little about a phone, but two versions can be compared
#   tools/measure.sh phone <device id> [team id]   real numbers. The phone has to be unlocked, not charging, and in the same state for every run
#
# The app is built as a second app, "kWeather measure", so the one on the phone stays as it is.
set -euo pipefail
cd "$(dirname "$0")/.."
kind=$1 device=$2 team=${3:-} seconds=${SECONDS_EACH:-15}
out=${OUT:-$(mktemp -d)}
common=(-project kWeather.xcodeproj -scheme kWeather -configuration Release -derivedDataPath "$out/build" -quiet)
# Its own name and number, and no App Group, so that it never touches the places or the widgets of the real app.
special=('SWIFT_ACTIVE_COMPILATION_CONDITIONS=IPHONE_DUO MEASURE' ID_SUFFIX=.measure CODE_SIGN_ENTITLEMENTS= 'INFOPLIST_KEY_CFBundleDisplayName=kWeather measure')
if [ "$kind" = simulator ]; then
    xcodebuild build "${common[@]}" -destination "id=$device" ARCHS=arm64 CODE_SIGNING_ALLOWED=NO "${special[@]}"
    app="$out/build/Build/Products/Release-iphonesimulator/kWeather.app"
    xcrun simctl install "$device" "$app"
else
    xcodebuild build "${common[@]}" -destination "id=$device" -allowProvisioningUpdates ${team:+DEVELOPMENT_TEAM=$team} "${special[@]}"
    app="$out/build/Build/Products/Release-iphoneos/kWeather.app"
    xcrun devicectl device install app --device "$device" "$app"
fi
id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")

run() {
    if [ "$kind" = simulator ]; then
        xcrun simctl launch --console-pty --terminate-running-process "$device" "$id" -scene "$1" -script "$2" -seconds "$seconds" -sound NO
    else
        xcrun devicectl device process launch --console --terminate-existing --device "$device" "$id" -scene "$1" -script "$2" -seconds "$seconds" -sound NO
    fi | tr -d '\r' | grep '^MEASURED' | sed 's/^MEASURED //' | tee -a "$out/results.jsonl" || echo "no answer: $1 $2" >&2
}

for scene in ${SCENES:-sunny partly rain snow storm wind fog sunrise sunset}; do run "$scene" idle; done
for script in ${SCRIPTS:-tabs play scrub places updates}; do run mixed "$script"; done
echo "Results: $out/results.jsonl" >&2
