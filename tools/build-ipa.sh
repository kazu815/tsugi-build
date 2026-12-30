#!/bin/bash
# The app for the iPad, unsigned: whoever installs it signs it.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild build -quiet -project ios/Tsugi.xcodeproj -scheme Tsugi -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/dd CURRENT_PROJECT_VERSION="${BUILD_NUMBER:-${GITHUB_RUN_NUMBER:-1}}" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
app=build/dd/Build/Products/Release-iphoneos/Tsugi.app
ls -la "$app"
file "$app/Tsugi"
test -d "$app/Metadata.appintents" || { echo "no App Intents metadata: the shortcut would be missing"; exit 1; }
rm -rf build/Payload build/Tsugi.ipa
mkdir -p build/Payload
cp -R "$app" build/Payload/
(cd build && zip -qry Tsugi.ipa Payload)
ls -la build/Tsugi.ipa
