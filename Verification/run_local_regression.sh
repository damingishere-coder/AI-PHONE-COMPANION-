#!/bin/zsh

set -euo pipefail

verification_dir="${0:A:h}"
project_dir="${verification_dir:h}"
cd "$project_dir"

export CLANG_MODULE_CACHE_PATH=/tmp/taya-clang-module-cache
export SWIFTPM_MODULECACHE_OVERRIDE=/tmp/taya-spm-module-cache
export XDG_CACHE_HOME=/tmp/taya-xdg-cache

swift test --disable-sandbox
swift test --disable-sandbox -c release --filter GeminiLiveCredentialSourceTests

find AIPhoneCompanion AIPhoneCompanionTests TayaMacApp TayaMacUITests Verification \
  -name '*.swift' -print0 \
  | xargs -0 -n 1 swiftc -frontend -parse

if ios_sdk_path="$(xcrun --sdk iphonesimulator --show-sdk-path 2>/dev/null)"; then
  developer_dir="$(xcode-select -p)"
  ios_validation_dir=/tmp/taya-ios-validation
  ios_module_cache=/tmp/taya-ios-swift-module-cache
  testing_frameworks="${developer_dir}/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks"
  testing_macros="${developer_dir}/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
  mkdir -p "$ios_validation_dir" "$ios_module_cache"

  rg --files AIPhoneCompanion -g '*.swift' -0 \
    | xargs -0 xcrun --sdk iphonesimulator swiftc \
      -emit-module \
      -emit-module-path "$ios_validation_dir/AIPhoneCompanionCore.swiftmodule" \
      -module-name AIPhoneCompanionCore \
      -parse-as-library \
      -target arm64-apple-ios17.0-simulator \
      -sdk "$ios_sdk_path" \
      -swift-version 6 \
      -strict-concurrency=complete \
      -module-cache-path "$ios_module_cache" \
      -enable-testing

  rg --files AIPhoneCompanionTests -g '*.swift' -0 \
    | xargs -0 xcrun --sdk iphonesimulator swiftc \
      -typecheck \
      -parse-as-library \
      -target arm64-apple-ios17.0-simulator \
      -sdk "$ios_sdk_path" \
      -swift-version 6 \
      -strict-concurrency=complete \
      -module-cache-path "$ios_module_cache" \
      -I "$ios_validation_dir" \
      -F "$testing_frameworks" \
      -load-plugin-library "$testing_macros"
  print 'Full iOS source and test type-check: PASS'
fi

plutil -lint \
  AIPhoneCompanion.xcodeproj/project.pbxproj \
  AIPhoneCompanion/PrivacyInfo.xcprivacy \
  Config/AIPhoneCompanion.entitlements \
  Config/AIPhoneCompanion.PersonalTeam.entitlements \
  Config/Info.plist \
  Config/Info-macOS.plist \
  Config/TayaMac.entitlements
xmllint --noout AIPhoneCompanion.xcodeproj/xcshareddata/xcschemes/AIPhoneCompanion.xcscheme
xmllint --noout AIPhoneCompanion.xcodeproj/xcshareddata/xcschemes/TayaMac.xcscheme
zsh -n Verification/configure_local_gemini_key.sh
jq empty \
  AIPhoneCompanion/Assets.xcassets/Contents.json \
  AIPhoneCompanion/Assets.xcassets/AppIcon.appiconset/Contents.json

icon_info="$(sips -g pixelWidth -g pixelHeight -g hasAlpha \
  AIPhoneCompanion/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png)"
grep -q 'pixelWidth: 1024' <<< "$icon_info"
grep -q 'pixelHeight: 1024' <<< "$icon_info"
grep -q 'hasAlpha: no' <<< "$icon_info"

if rg -n --glob '*.swift' 'Gemini|gemini' \
  AIPhoneCompanion/Domain \
  AIPhoneCompanion/Services \
  AIPhoneCompanion/Features; then
  print -u2 'Provider boundary check failed.'
  exit 1
fi

if rg -l --hidden \
  --glob '!Documentation/**' \
  --glob '!AIPhoneCompanionTests/**' \
  --glob '!Verification/**' \
  --glob '!Config/Secrets.xcconfig' \
  --glob '!Config/Secrets.xcconfig.example' \
  --glob '!.env.example' \
  '(AIza[0-9A-Za-z_-]{20,}|AQ\.[0-9A-Za-z_-]{20,})' .; then
  print -u2 'Possible Google API key found.'
  exit 1
fi

if rg -l --hidden \
  --glob '!Documentation/**' \
  --glob '!AIPhoneCompanionTests/**' \
  --glob '!Verification/**' \
  --glob '!Config/Secrets.xcconfig' \
  --glob '!Config/Secrets.xcconfig.example' \
  --glob '!.env.example' \
  'GEMINI_(API_KEY|EPHEMERAL_TOKEN)\s*=\s*"[^"$][^"]+"' .; then
  print -u2 'Possible embedded realtime credential found.'
  exit 1
fi

if rg -n 'GEMINI_(API_KEY|LIVE_MODEL) = "";' \
  AIPhoneCompanion.xcodeproj/project.pbxproj; then
  print -u2 'Target settings override the local xcconfig credential path.'
  exit 1
fi

rg -q 'DEVELOPMENT_TEAM = "\$\(APPLE_DEVELOPMENT_TEAM\)"' \
  AIPhoneCompanion.xcodeproj/project.pbxproj
rg -q 'PRODUCT_BUNDLE_IDENTIFIER = "\$\(APP_BUNDLE_IDENTIFIER\)"' \
  AIPhoneCompanion.xcodeproj/project.pbxproj
rg -q '#include\? "Secrets.xcconfig"' Config/Shared.xcconfig
rg -q 'INFOPLIST_FILE = Config/Info.plist;' \
  AIPhoneCompanion.xcodeproj/project.pbxproj
rg -q 'CODE_SIGN_ENTITLEMENTS = Config/AIPhoneCompanion.entitlements;' \
  AIPhoneCompanion.xcodeproj/project.pbxproj
rg -q 'CODE_SIGN_ENTITLEMENTS = Config/TayaMac.entitlements;' \
  AIPhoneCompanion.xcodeproj/project.pbxproj
rg -q 'PRODUCT_BUNDLE_IDENTIFIER = "\$\(MAC_APP_BUNDLE_IDENTIFIER\)"' \
  AIPhoneCompanion.xcodeproj/project.pbxproj
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.developer.devicecheck.appattest-environment' \
  Config/AIPhoneCompanion.entitlements)" = '$(APP_ATTEST_ENVIRONMENT)'
test "$(xcodebuild -project AIPhoneCompanion.xcodeproj -scheme AIPhoneCompanion \
  -configuration Debug -showBuildSettings 2>/dev/null \
  | awk '/ APP_ATTEST_ENVIRONMENT = / { print $3; exit }')" = development
test "$(xcodebuild -project AIPhoneCompanion.xcodeproj -scheme AIPhoneCompanion \
  -configuration Release -showBuildSettings 2>/dev/null \
  | awk '/ APP_ATTEST_ENVIRONMENT = / { print $3; exit }')" = production
test "$(plutil -extract GEMINI_API_KEY raw Config/Info.plist)" = '$(GEMINI_API_KEY)'
test "$(plutil -extract GEMINI_EPHEMERAL_TOKEN raw Config/Info.plist)" = '$(GEMINI_EPHEMERAL_TOKEN)'
test "$(plutil -extract GEMINI_LIVE_MODEL raw Config/Info.plist)" = '$(GEMINI_LIVE_MODEL)'
test "$(plutil -extract UIBackgroundModes.0 raw Config/Info.plist)" = 'audio'
rg -q '^GEMINI_LIVE_MODEL = gemini-3\.1-flash-live-preview$' \
  Config/Shared.xcconfig
test "$(plutil -extract LSRequiresIPhoneOS raw Config/Info.plist)" = true
if plutil -extract LSRequiresIPhoneOS raw Config/Info-macOS.plist >/dev/null 2>&1; then
  print -u2 'Mac Info.plist must not require iPhone OS.'
  exit 1
fi
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.device.audio-input' \
  Config/TayaMac.entitlements)" = true
test "$(/usr/libexec/PlistBuddy -c \
  'Print :com.apple.security.network.client' \
  Config/TayaMac.entitlements)" = true

print 'Local V1 regression: PASS'
print 'Simulator execution, Gemini Live, real-device audio and TestFlight are separate verification gates.'
