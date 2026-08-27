#!/bin/zsh

set -euo pipefail

verification_dir="${0:A:h}"
project_dir="${verification_dir:h}"
cd "$project_dir"

command -v xcodebuild >/dev/null
command -v plutil >/dev/null

developer_dir="$(xcode-select -p)"
if [[ "$developer_dir" != */Xcode.app/Contents/Developer ]]; then
  print -u2 '必须先选择完整 Xcode，才能运行 Mac 回归。'
  exit 1
fi

project='AIPhoneCompanion.xcodeproj'
scheme='TayaMac'
destination='platform=macOS,arch=arm64'
derived_data='/tmp/taya-macos-regression-derived'
archive_root="$(mktemp -d /tmp/taya-macos-regression.XXXXXX)"
archive_path="${archive_root}/TayaMac.xcarchive"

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
  GEMINI_API_KEY= \
  GEMINI_EPHEMERAL_TOKEN= \
  REALTIME_VOICE_TOKEN_BROKER_URL= \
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
  -destination 'generic/platform=macOS' \
  -archivePath "$archive_path" \
  -derivedDataPath "$derived_data" \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
  CODE_SIGNING_ALLOWED=NO \
  GEMINI_API_KEY= \
  GEMINI_EPHEMERAL_TOKEN= \
  REALTIME_VOICE_TOKEN_BROKER_URL= \
  archive

archive_app="${archive_path}/Products/Applications/TayaMac.app"
test -f "${archive_app}/Contents/MacOS/TayaMac"
test -f "${archive_app}/Contents/Resources/PrivacyInfo.xcprivacy"
plutil -lint \
  "${archive_app}/Contents/Info.plist" \
  "${archive_app}/Contents/Resources/PrivacyInfo.xcprivacy"
test "$(plutil -extract GEMINI_LIVE_MODEL raw "${archive_app}/Contents/Info.plist")" = \
  'gemini-3.1-flash-live-preview'
test -z "$(plutil -extract GEMINI_API_KEY raw "${archive_app}/Contents/Info.plist")"
test -z "$(plutil -extract GEMINI_EPHEMERAL_TOKEN raw "${archive_app}/Contents/Info.plist")"
test -z "$(plutil -extract REALTIME_VOICE_TOKEN_BROKER_URL raw "${archive_app}/Contents/Info.plist")"
test "$(plutil -extract REALTIME_VOICE_SEARCH_ENABLED raw "${archive_app}/Contents/Info.plist")" = NO

if plutil -extract LSRequiresIPhoneOS raw "${archive_app}/Contents/Info.plist" >/dev/null 2>&1; then
  print -u2 'Mac Archive 意外包含 iPhone-only 标记。'
  exit 1
fi

sensitive_file="$(find "$archive_app" -type f \
  \( -name '.env' -o -name '*Secrets*' -o -name '*.xcconfig' \) \
  -print -quit)"
if [[ -n "$sensitive_file" ]]; then
  print -u2 "Mac Archive 中出现敏感配置文件：${sensitive_file}"
  exit 1
fi

if grep -R -a -l -E '(AIza[0-9A-Za-z_-]{20,}|AQ\.[0-9A-Za-z_-]{20,})' "$archive_app"; then
  print -u2 'Mac Archive 中疑似包含 Google 凭据。'
  exit 1
fi

print "Unsigned Mac Archive: ${archive_path}"
print 'Mac build/unit/integration/UI/analyze/security regression: PASS'
print '真实 Gemini、麦克风、扬声器、耳机、设备切换、断网恢复和 20 分钟通话仍是本机人工验收门禁。'
