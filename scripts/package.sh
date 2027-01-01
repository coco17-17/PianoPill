#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
derived="$PWD/.build/DerivedData"
dist="$PWD/dist"
bundle_id=io.pianopill.PianoPill

xcodebuild build -project PianoPill.xcodeproj -scheme PianoPill \
  -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$derived" ARCHS=arm64 CODE_SIGNING_ALLOWED=NO

mkdir -p "$dist"
work=$(mktemp -d "$dist/.package.XXXXXXXX")
stage="$work/volume"
mount="$work/mounted"
mounted=false

cleanup() {
    if [[ $mounted == true ]]; then
        hdiutil detach "$mount" || return 1
    fi
    rm -rf "$work"
}
trap cleanup EXIT

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

mkdir "$stage" "$mount"
app="$stage/PianoPill.app"
ditto "$derived/Build/Products/Release/PianoPill.app" "$app"
plist="$app/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Invalid app version: $version"
if [[ ${GITHUB_REF_TYPE:-} == tag && ${GITHUB_REF_NAME:-} != "v$version" ]]; then
    fail "The release tag must match the app version v$version."
fi
[[ $(plutil -extract CFBundleIdentifier raw "$plist") == "$bundle_id" ]] || fail "Unexpected bundle ID."
[[ $(plutil -extract LSUIElement raw "$plist") == true ]] || fail "Expected a menu bar app."
[[ $(lipo -archs "$app/Contents/MacOS/PianoPill") == arm64 ]] || fail "Expected an arm64 executable."
icon=$(plutil -extract CFBundleIconFile raw "$plist")
cmp "PianoPill/Resources/PianoPill.icns" "$app/Contents/Resources/$icon"

codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"
ln -s /Applications "$stage/Applications"
installer="$PWD/PianoPill/Resources/Installer.icns"
cp "$installer" "$stage/.VolumeIcon.icns"

file="PianoPill-$version-arm64.dmg"
image="$work/$file"
editable="$work/editable.dmg"
hdiutil create -volname PianoPill -fs HFS+ -format UDRW -srcfolder "$stage" "$editable"
hdiutil attach -nobrowse -noautoopen -mountpoint "$mount" "$editable"
mounted=true
SetFile -a C "$mount"
hdiutil detach "$mount"
mounted=false
hdiutil convert "$editable" -format UDZO -o "$image"

# Finder stores the file icon separately from the icon inside the volume.
swift - "$installer" "$image" <<'SWIFT'
import AppKit
let args = CommandLine.arguments
guard let icon = NSImage(contentsOfFile: args[1]),
      NSWorkspace.shared.setIcon(icon, forFile: args[2]) else { exit(1) }
SWIFT
[[ $(GetFileInfo -aC "$image") == 1 ]] || fail "Missing disk image icon."
codesign --sign - --timestamp=none --identifier "$bundle_id.dmg" "$image"
codesign --verify --strict --verbose=2 "$image"
hdiutil verify "$image"

hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" "$image"
mounted=true
codesign --verify --deep --strict --verbose=2 "$mount/PianoPill.app"
cmp "$installer" "$mount/.VolumeIcon.icns"
[[ $(GetFileInfo -aC "$mount") == 1 ]] || fail "Missing custom volume icon flag."
[[ $(readlink "$mount/Applications") == /Applications ]] || fail "Missing Applications link."
hdiutil detach "$mount"
mounted=false

(
    cd "$work"
    shasum -a 256 "$file" > "$file.sha256"
    shasum -a 256 --check --strict "$file.sha256"
    cat "$file.sha256"
)
if [[ -d "$dist/PianoPill.app" ]]; then
    mv "$dist/PianoPill.app" "$work/previous.app"
fi
mv "$app" "$image" "$image.sha256" "$dist/"
