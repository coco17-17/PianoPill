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

helper="PianoPillLockKeyboard-$version-GUI-arm64"
folder="$work/$helper"
setup="PianoPill Lock Keyboard.app"
contents="$folder/$setup/Contents"
agent="$contents/Helpers/PianoPillLockKeyboard"
mkdir -p "$contents"/{MacOS,Helpers,Resources}
swiftc -parse-as-library LockScreen/LockScreenKeyboard.swift LockScreen/Tests.swift -o "$work/lock-tests"
"$work/lock-tests"
flags=(-target arm64-apple-macos14.0 -swift-version 5 -strict-concurrency=complete -Osize -parse-as-library)
swiftc "${flags[@]}" LockScreen/Agent.swift LockScreen/LockScreenKeyboard.swift -o "$agent"
codesign --force --sign - --timestamp=none --identifier io.pianopill.LockKeyboard "$agent"
swiftc "${flags[@]}" PianoPill/Core/L10n.swift LockScreen/Installer.swift -o "$contents/MacOS/Installer"
cp LockScreen/manage.sh "$installer" "$contents/Resources/"
cp LockScreen/README.md LICENSE "$folder/"
info="$contents/Info.plist"
plutil -create xml1 "$info"
plutil -insert CFBundlePackageType -string APPL "$info"
plutil -insert CFBundleIdentifier -string io.pianopill.LockKeyboardInstaller "$info"
plutil -insert CFBundleName -string "PianoPill Lock Keyboard" "$info"
plutil -insert CFBundleExecutable -string Installer "$info"
plutil -insert CFBundleIconFile -string Installer.icns "$info"
plutil -insert CFBundleShortVersionString -string "$version" "$info"
plutil -insert CFBundleVersion -string "$(plutil -extract CFBundleVersion raw "$plist")" "$info"
plutil -insert LSMinimumSystemVersion -string 14.0 "$info"
plutil -insert CFBundleLocalizations -json '["zh-Hans","en"]' "$info"
codesign --force --sign - --timestamp=none "$folder/$setup"
ditto -c -k --keepParent --norsrc "$folder" "$folder.zip"
ditto -x -k "$folder.zip" "$work/verify"
unpacked="$work/verify/$helper"
contents="$unpacked/$setup/Contents"
agent="$contents/Helpers/PianoPillLockKeyboard"
[[ -x "$contents/MacOS/Installer" && -x "$agent" ]] || fail "Helper executable missing."
[[ $(lipo -archs "$agent") == arm64 && $(lipo -archs "$contents/MacOS/Installer") == arm64 ]] || fail "Expected arm64."
bash -n "$contents/Resources/manage.sh"
codesign --verify --deep --strict --verbose=2 "$unpacked/$setup"
codesign --verify --strict --verbose=2 -R='identifier "io.pianopill.LockKeyboard"' "$agent"
diff -qr "$folder" "$unpacked"

(
    cd "$work"
    for asset in "$file" "$helper.zip"; do
        shasum -a 256 "$asset" > "$asset.sha256"
        shasum -a 256 --check --strict "$asset.sha256"
        cat "$asset.sha256"
    done
)
if [[ -d "$dist/PianoPill.app" ]]; then
    mv "$dist/PianoPill.app" "$work/previous.app"
fi
mv "$app" "$image" "$image.sha256" "$folder.zip" "$folder.zip.sha256" "$dist/"
