#!/bin/bash
# Makes build/PlumaPlot.dmg, and checks what is in it.
#
# Usage: scripts/build-dmg.sh 1.2.0 42    (version and build number)
#
# For a DMG that others can open, set these. Without them the app only has a signature without an identity, which is
# enough to try it on one's own Mac.
#   SIGNING_TEAM       The team of the Developer ID Application certificate, which has to be in the keychain
#   NOTARY_KEY_FILE    A key of the App Store Connect API, AuthKey_….p8
#   NOTARY_KEY_ID      Its ID
#   NOTARY_ISSUER_ID   The issuer of the team's keys
set -euo pipefail

version=${1-} build=${2-}
if ! [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $build =~ ^[0-9]+$ ]]; then
    echo "Usage: $0 1.2.0 42    (version and build number)" >&2
    exit 2
fi
team=${SIGNING_TEAM-}
if [[ -n $team ]]; then
    : "${NOTARY_KEY_FILE:?is missing}" "${NOTARY_KEY_ID:?is missing}" "${NOTARY_ISSUER_ID:?is missing}"
    identity='Developer ID Application'
    signing=(DEVELOPMENT_TEAM="$team" OTHER_CODE_SIGN_FLAGS=--timestamp)
else
    identity=-
    signing=()
fi

cd "$(dirname "$0")/.."
archive=build/PlumaPlot.xcarchive
content=build/dmg
dmg=build/PlumaPlot.dmg
rm -rf "$archive" "$content" "$dmg"

# The destination is any Mac, for both Apple silicon and Intel. An archive has no access for debuggers, which
# notarization doesn't allow. It needs the hardened runtime as well.
xcodebuild archive -quiet -project PlumaPlot.xcodeproj -scheme PlumaPlot -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath build/release -archivePath "$archive" \
    MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$identity" ENABLE_HARDENED_RUNTIME=YES \
    ${signing[@]+"${signing[@]}"}

mkdir -p "$content"
ditto "$archive/Products/Applications/PlumaPlot.app" "$content/PlumaPlot.app"
ln -s /Applications "$content/Applications"
cp APP-LICENSE.md "$content/License.txt"

# Now and then another process still looks at the new files, and hdiutil says that the resource is busy.
for attempt in 1 2 3; do
    hdiutil create -quiet -volname PlumaPlot -srcfolder "$content" -fs HFS+ -format UDZO -ov "$dmg" && break
    [[ $attempt -lt 3 ]] || { echo "The DMG can't be created." >&2; exit 1; }
    sleep 10
done

if [[ -n $team ]]; then
    codesign --sign "$identity" --timestamp "$dmg"
    notary=(--key "$NOTARY_KEY_FILE" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
    # It can end well even if Apple refuses, so the answer counts. The log says what was wrong.
    answer=$(xcrun notarytool submit "$dmg" "${notary[@]}" --wait --timeout 45m --output-format json) || true
    echo "$answer"
    if [[ $(plutil -extract status raw -o - - <<<"$answer" || true) != Accepted ]]; then
        xcrun notarytool log "$(plutil -extract id raw -o - - <<<"$answer")" "${notary[@]}" >&2 || true
        echo "Apple didn't notarize the DMG." >&2
        exit 1
    fi
    xcrun stapler staple "$dmg"
fi

# What people will download, not what it was made of.
mount=$(mktemp -d)
trap 'hdiutil detach -quiet "$mount" || hdiutil detach -quiet -force "$mount" || true; rmdir "$mount" || true' EXIT
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$mount" "$dmg"
app=$mount/PlumaPlot.app
check() {
    if [[ $2 != "$3" ]]; then
        echo "The DMG is wrong: $1 is \"$2\" instead of \"$3\"." >&2
        exit 1
    fi
}
info() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Contents/Info.plist"; }
entitlements=$(codesign -d --entitlements - --xml "$app" 2>/dev/null)
entitlement() { plutil -extract "${1//./\\.}" raw -o - - <<<"$entitlements" 2>/dev/null || echo none; }

codesign --verify --deep --strict "$app"
check "the version" "$(info CFBundleShortVersionString)" "$version"
check "the build number" "$(info CFBundleVersion)" "$build"
check "the list of processors" "$(lipo -archs "$app/Contents/MacOS/PlumaPlot" | tr ' ' '\n' | sort | xargs)" "arm64 x86_64"
check "the sandbox" "$(entitlement com.apple.security.app-sandbox)" true
check "the hardened runtime" "$(codesign -dv "$app" 2>&1 | grep -c 'flags=.*runtime')" 1
check "access for debuggers" "$(entitlement com.apple.security.get-task-allow)" none
check "the link to Applications" "$(readlink "$mount/Applications")" /Applications
cmp APP-LICENSE.md "$mount/License.txt"
if [[ -n $team ]]; then
    # As on the Mac of someone who downloads it.
    spctl --assess --type execute --verbose=2 "$app"
    xcrun stapler validate -q "$dmg"
fi

echo "$dmg"
