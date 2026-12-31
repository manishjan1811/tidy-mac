#!/bin/bash
# One universal iOS app, ad hoc signed for Sideloadly to sign with the user's own account.
set -euo pipefail
cd "$(dirname "$0")"
platform=${1:-iphoneos}
case "$platform" in
    iphoneos) target=arm64-apple-ios17.0; system=iPhoneOS ;;
    iphonesimulator) target="$(uname -m)-apple-ios17.0-simulator"; system=iPhoneSimulator ;;
    *) exit 2 ;;
esac
sdk=$(xcrun --sdk "$platform" --show-sdk-path)
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-ios.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
app="$work/Payload/Tidy.app"
icons="$work/Assets.xcassets/AppIcon.appiconset"
mkdir -p "$app" "$icons" "$work/icons"
xcrun swiftc BuildTools/*.swift -o "$work/render"
"$work/render" "$work/icons" "$work/icon.icns"
cp "$work/icons/icon_512x512@2x.png" "$icons/Icon.png"
echo '{"info":{"author":"xcode","version":1}}' > "$work/Assets.xcassets/Contents.json"
echo '{"images":[{"filename":"Icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > "$icons/Contents.json"
xcrun actool "$work/Assets.xcassets" --compile "$app" --platform "$platform" --minimum-deployment-target 17.0 --target-device iphone --target-device ipad --app-icon AppIcon --output-partial-info-plist "$work/icons.plist"
cp Info.plist "$app/Info.plist"
/usr/libexec/PlistBuddy -c "Merge '$work/icons.plist'" "$app/Info.plist"
plutil -replace CFBundleSupportedPlatforms -json "[\"$system\"]" "$app/Info.plist"
plutil -convert binary1 "$app/Info.plist"
cp "$work/icons/icon_128x128.png" "$app/TidyMark.png"
cp PrivacyInfo.xcprivacy Art/*.webp "$app/"
xcrun --sdk "$platform" swiftc -sdk "$sdk" -target "$target" -swift-version 5 -parse-as-library -O -whole-module-optimization -module-name Tidy -Xlinker -rpath -Xlinker @executable_path/Frameworks App/*.swift -o "$app/Tidy"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
if [[ "$platform" == iphoneos ]]; then
    (cd "$work" && /usr/bin/zip -qr Tidy.ipa Payload)
    mv "$work/Tidy.ipa" .
    shasum -a 256 Tidy.ipa > Tidy.ipa.sha256
else
    ditto "$app" "$work/Simulator.app"
    ditto "$work/Simulator.app" "${SIM_TARGET:?}/Tidy.app"
fi
