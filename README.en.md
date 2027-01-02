<p align="center">
  <img src="docs/images/pianopill.png" width="108" alt="PianoPill">
</p>

<h1 align="center">PianoPill</h1>

<p align="center">
  Tap the edge of your screen for a keyboard and editing shortcuts.
</p>

<p align="center">
  <strong>0.1.2</strong> · macOS 14+ · arm64 · Swift · <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <strong><a href="https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg">Download DMG</a></strong> ·
  <a href="https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg.sha256">SHA-256</a> ·
  <strong><a href="https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPillLockKeyboard-0.1.2-GUI-arm64.zip">Lock screen helper GUI ZIP</a></strong> ·
  <a href="https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPillLockKeyboard-0.1.2-GUI-arm64.zip.sha256">SHA-256</a> ·
  <a href="https://github.com/coco17-17/PianoPill/releases/tag/v0.1.2">Release notes</a>
</p>

<p align="center">
  <a href="README.md">简体中文</a> · <strong>English</strong> ·
  <a href="#install-and-type">Install</a> · <a href="#build">Build</a> ·
  <a href="docs/Verification.md">Verification</a>
</p>

PianoPill is a native macOS keyboard designed for touch. Focus a text field to bring up the keyboard automatically, or tap the slim handle on the right to copy a selection or undo an edit. The keyboard and shortcut menu leave typing focus in your app.

![Light full keyboard with ABC, language, Voice, Split and hide controls](docs/images/keyboard-en.png)

## Install and type

<img align="right" src="docs/images/installer.png" width="84" alt="PianoPill disk image">

1. Download the [PianoPill v0.1.2 DMG](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg). Use its [SHA-256 checksum](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg.sha256) to [verify the download](docs/Verification.md#sha-256). The app and image are ad hoc signed and have no Apple notarization.
2. Open the DMG, drag `PianoPill.app` to `Applications`, eject the image and launch the installed copy. Look halfway down the right edge of the screen.
3. Click in a blank TextEdit document, tap the handle and choose **Open Keyboard**. If prompted, [set up access](#access-and-login) and return to the document.
4. The keyboard initially prefers Pinyin - Simplified. Type `nihao` and choose 你好 from the input method's candidates. Tap **中** beside **Voice** to switch to English and type `piano`. Tap **EN** to return to Chinese.

## Edge handle and clipboard

<p align="center">
  <img src="docs/images/shortcuts-en.png" width="350" alt="Edge handle and menu with editing shortcuts and a dark mode switch">
  &nbsp;&nbsp;
  <img src="docs/images/clipboard-en.png" width="273" alt="Clipboard History with four sample items">
</p>

| Task | Gesture |
| --- | --- |
| Open or dismiss shortcuts | Tap or lightly swipe the handle. Open the keyboard or clipboard, or choose Select All, Copy, Paste, Line End, Undo, Redo, Return or Delete. |
| Move the handle | Hold for about half a second, then drag. The handle docks to the nearer side and remembers its height. Choose **Reset Position** from the menu bar if you lose it. |
| Switch themes | Choose **Switch to Dark Mode** or **Switch to Light Mode** at the bottom. PianoPill starts in light mode and saves your choice. A pale dot marks the center of the dark handle. |
| Reuse text | Choose **Clipboard History > Turn On Clipboard History**. Tap an item to copy it back to the system clipboard, then choose **Paste** to insert it. |

History is off by default. Enabling it reads the current text and tracks new copies even with the panel closed. Up to 30 distinct plain text items stay in memory, each limited to 10,000 UTF-8 bytes. Rapid copies can skip intermediate items. If reading pauses, review paste access and tap **Retry**.

**Stop & Clear** or quitting clears the history and leaves the system clipboard intact. PianoPill skips common concealed, transient and generated markers. Unmarked sensitive text may still appear. Stop history from the menu bar before copying secrets.

## Keyboard and voice

![Dark split keyboard with language and Voice on the left and Merge on the right](docs/images/split-en.png)

- Tap **Split** or **Merge** in the header. Drag the free space in the header to move the keyboard. Both halves move together. Hold and slide on Space to move the caret. Hold Delete to repeat.
- Tap Shift, Control, Option or Command before the next key. Combine modifiers or tap again to cancel. For example, tap `Shift`, `a`, `a` on the English keyboard to type `Aa`.
- Choose preferred Chinese and English sources in **Settings & Access > Input Sources**. Add missing sources under **System Settings > Keyboard > Text Input > Edit**. The interface language is independent of the input source.

<img src="docs/images/voice-en.gif" width="443" alt="Voice changes to amber Waiting, then a blue waveform and Stop once Dictation is confirmed">

Enable Dictation in **System Settings > Keyboard**, focus a field and tap **Voice**. Amber means waiting. Speak when the blue waveform appears. Tap again to stop. If your app lacks a Dictation menu, choose **Tap Shortcut** or **Push to Talk** under **Settings & Access > Voice** and match your system or input method shortcut. Push to Talk releases on finger lift, app switch or after 60 seconds. The system or input method handles audio and recognition. PianoPill does not record audio.

## Access and login

<p align="center">
  <img src="docs/images/settings-en.png" width="542" alt="General settings for login, Lock Screen, interface language and handle size">
</p>

Click the keyboard icon in the menu bar and choose **Settings & Access > Access**. **Keyboard input** sends keystrokes, editing commands and voice shortcuts. **Auto-show and Dictation** use access to the target app. They are checked separately.

1. Choose **Open System Settings** in the setup guide and follow the path under **Privacy & Security**. You can add PianoPill even without a focused target app.
2. Use **Show in Finder** to identify the running copy. Add it with `+` if missing and turn it on. To check a specific app, focus a field in that app and reopen the guide. Where available, select the target app for auto-show and Dictation.
3. Return for an automatic check or click **Check Again**. Return to your field and try again. Blocked keys are discarded.

**Input still blocked after an update?** Restart PianoPill. If the guide still reports missing access even though the switch is on, click **Show in Finder**. In the privacy pane indicated by the guide, select the old PianoPill entry and click `-`. Use `+` to add the copy of `PianoPill.app` you just located, turn it on and check again.

Under **General**, change the handle size, set the interface language or disable automatic display. Auto-show also works in Finder search, System Settings search and Spotlight. It checks control type, protection flags and editability without reading field contents. It skips recognized secure and read-only controls. Leaving the field closes an automatically opened keyboard. A manually opened keyboard stays open.

On first launch from the system or user Applications folder, PianoPill tries to register **Open at login**. Turn it off or check for pending approval in **General**. macOS handles passwords before login. Click **Open Lock Screen Settings** and enable [Accessibility Keyboard](https://support.apple.com/guide/mac-help/mchlaa57f797/mac) under **Accessibility Options**.

For the macOS keyboard on a locked session, download the [graphical installer](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPillLockKeyboard-0.1.2-GUI-arm64.zip). Extract the ZIP in Finder, double-click **PianoPill Lock Keyboard.app** and click **Install**. To remove the helper, reopen the same app and click **Uninstall**. Both actions work without Terminal and leave the desktop app and its permissions in place.

Turn off **Fade panel after inactivity** in Accessibility Keyboard options to keep the keyboard visible while waiting. See the [helper guide](LockScreen/README.md).

## Build

Use Xcode 26 or later on an Apple silicon Mac. Open the shared scheme in `PianoPill.xcodeproj` or run these commands at the repository root.

```sh
xcodebuild test -project PianoPill.xcodeproj -scheme PianoPill \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$PWD/.build/DerivedData" -parallel-testing-enabled NO \
  CODE_SIGN_IDENTITY=- ARCHS=arm64
./scripts/package.sh
```

Find the app, DMG, standalone lock screen helper ZIP and both SHA-256 checksums in `dist/`. [GitHub Actions](.github/workflows/ci.yml) tests and uploads the installer for pull requests and pushes to `main`. A matching `vX.Y.Z` tag publishes a GitHub Release.

[Regenerate artwork and screenshots](docs/Verification.md#previews) · [MIT License](LICENSE)
