#!/bin/zsh

set -euo pipefail

verification_dir="${0:A:h}"
project_dir="${verification_dir:h}"
cd "$project_dir"

command -v xcodebuild >/dev/null
command -v xcrun >/dev/null
command -v jq >/dev/null

developer_dir="$(xcode-select -p)"
if [[ "$developer_dir" != */Xcode.app/Contents/Developer ]]; then
  print -u2 'A full Xcode installation must be selected with xcode-select.'
  exit 1
fi

simulator_json="$(xcrun simctl list devices available -j)"
simulator_id="$(jq -r \
  '.devices[][] | select(.isAvailable == true and .name == "iPhone 17 Pro") | .udid' \
  <<< "$simulator_json" | head -n 1)"
if [[ -z "$simulator_id" ]]; then
  simulator_id="$(jq -r \
    '.devices[][] | select(.isAvailable == true and (.name | startswith("iPhone"))) | .udid' \
    <<< "$simulator_json" | head -n 1)"
fi
if [[ -z "$simulator_id" ]]; then
  print -u2 'No available iPhone Simulator was found.'
  exit 1
fi

project='AIPhoneCompanion.xcodeproj'
scheme='AIPhoneCompanion'
destination="platform=iOS Simulator,id=${simulator_id}"
derived_data='/tmp/taya-xcode-regression-derived'
archive_root="$(mktemp -d /tmp/taya-xcode-regression.XXXXXX)"
archive_path="${archive_root}/AIPhoneCompanion.xcarchive"

print "Using Simulator ${simulator_id}"

xcodebuild \
  -project "$project" \
  -scheme "$scheme" \
  -destination "$destination" \
  -derivedDataPath "$derived_data" \
  clean test

xcodebuild \
  -project "$project" \
  -scheme "$scheme" \
  -configuration Release \
  -destination "$destination" \
  -derivedDataPath "$derived_data" \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
  CODE_SIGNING_ALLOWED=NO \
  build

xcodebuild \
  -project "$project" \
  -scheme "$scheme" \
  -configuration Debug \
  -destination "$destination" \
  -derivedDataPath "$derived_data" \
  CODE_SIGNING_ALLOWED=NO \
  analyze

xcodebuild \
  -project "$project" \
  -scheme "$scheme" \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$archive_path" \
  -derivedDataPath "$derived_data" \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
  CODE_SIGNING_ALLOWED=NO \
  archive

archive_app="${archive_path}/Products/Applications/AIPhoneCompanion.app"
test -f "${archive_app}/AIPhoneCompanion"
test -f "${archive_app}/PrivacyInfo.xcprivacy"
plutil -lint "${archive_app}/Info.plist" "${archive_app}/PrivacyInfo.xcprivacy"
test "$(plutil -extract GEMINI_LIVE_MODEL raw "${archive_app}/Info.plist")" = \
  'gemini-3.1-flash-live-preview'
test -z "$(plutil -extract GEMINI_API_KEY raw "${archive_app}/Info.plist")"
test -z "$(plutil -extract GEMINI_EPHEMERAL_TOKEN raw "${archive_app}/Info.plist")"
test "$(plutil -extract UIBackgroundModes.0 raw "${archive_app}/Info.plist")" = 'audio'

sensitive_file="$(find "$archive_app" -type f \
  \( -name '.env' -o -name '*Secrets*' -o -name '*.xcconfig' \) \
  -print -quit)"
if [[ -n "$sensitive_file" ]]; then
  print -u2 "Unexpected sensitive configuration in Archive: ${sensitive_file}"
  exit 1
fi

if grep -R -a -l -E '(AIza[0-9A-Za-z_-]{20,}|AQ\.[0-9A-Za-z_-]{20,})' "$archive_app"; then
  print -u2 'Possible Google API key found in Archive.'
  exit 1
fi

print "Unsigned Archive: ${archive_path}"
print 'Full Xcode V1 regression: PASS'
print 'Gemini Live, real-device audio, signing and TestFlight remain separate gates.'
