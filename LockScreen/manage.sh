#!/bin/bash
set -euo pipefail

if [[ $EUID == 0 ]]; then
    echo "Run as the signed-in user." >&2
    exit 1
fi

label=io.pianopill.LockKeyboard
domain="gui/$UID"
plist="$HOME/Library/LaunchAgents/$label.plist"
folder="$HOME/Library/Application Support/PianoPill"
binary="$folder/PianoPillLockKeyboard"

case "${1:-}" in
    install)
        source="${2:-$(dirname "$0")/PianoPillLockKeyboard}"
        codesign --verify --strict -R="identifier \"$label\"" "$source"
        if [[ -e "$plist" || -e "$binary" ]]; then
            echo "Remove the existing helper before reinstalling." >&2
            exit 1
        fi
        mkdir -p "$folder" "$(dirname "$plist")"
        trap 'rm -f "$binary" "$plist"' ERR
        install -m 755 "$source" "$binary"
        plutil -create xml1 "$plist"
        plutil -insert Label -string "$label" "$plist"
        plutil -insert ProgramArguments -json '[]' "$plist"
        plutil -insert ProgramArguments.0 -string "$binary" "$plist"
        plutil -insert LimitLoadToSessionType -string Aqua "$plist"
        plutil -insert RunAtLoad -bool true "$plist"
        plutil -lint "$plist"
        launchctl bootstrap "$domain" "$plist"
        trap - ERR
        ;;
    uninstall)
        if launchctl print "$domain/$label" >/dev/null 2>&1; then
            launchctl bootout "$domain/$label"
        fi
        rm -f "$plist" "$binary"
        ;;
    *)
        echo "Usage: $0 install [binary] | uninstall" >&2
        exit 2
        ;;
esac
