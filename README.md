# PianoPill

[简体中文](#简体中文) · [English](#english) · [构建 / Build](#build) · [验证记录 / Verification](docs/Verification.md) · [版本说明 / Release notes](docs/ReleaseNotes.md)

## 简体中文

PianoPill 是一款原生 Swift 屏幕键盘, 适用于运行 macOS 14 或更高版本的 arm64 设备. 点悬浮胶囊上的**键盘**就能输入, 点**语音**可调用系统听写或输入法的语音快捷键. 胶囊与键盘使用非激活面板, 让光标留在正在编辑的应用中.

<img src="docs/images/pill-zh.png" alt="PianoPill 悬浮胶囊, 从左到右是拖动区、键盘、语音和编辑轮盘" width="194">

![中文界面下的完整屏幕键盘](docs/images/keyboard-zh.png)

### 第一次使用

1. 在可信的构建中取得同一组 DMG 和 SHA-256 校验文件, 按[安装与验证](docs/ReleaseNotes.md)核对后将 PianoPill 拖到"应用程序"并启动. 应用和镜像均为 ad hoc 签名, 未经 Apple 公证.
2. 打开菜单栏的 **PianoPill > 设置与权限 > 权限**, 点**请求授权**. 在**系统设置 > 隐私与安全性 > 辅助功能**中允许 PianoPill, 返回后点**重新检查**. 更换路径或更新签名后请复查权限.
3. 在文本编辑等应用里点入空白文本框, 再点胶囊上的**键盘**. 点 **EN** 输入 `piano`, 然后点 **中**, 用简体拼音输入 `nihao`, 选中"你好"后按空格确认. 也可按数字选词, 用 `-` 和 `=` 翻页. 候选和选词规则以当前输入法为准.
4. 在**设置与权限 > 输入法**为两个语言键分别指定已启用的输入源. 自动选择会优先沿用当前匹配的输入源, 然后尝试简体拼音或 ABC. 缺少输入源时, 在**系统设置 > 键盘 > 文字输入 > 编辑**中添加, 再回到 PianoPill 刷新.

切换界面语言与切换输入法相互独立. 在**常规**中可选跟随系统、简体中文或英文. 只有按下**中**或 **EN** 才会请求切换输入源.

### 语音输入

| 在"设置与权限 > 语音"中选择 | 使用方式 |
| --- | --- |
| 系统听写 | 先在"系统设置 > 键盘"中启用听写, 确认"权限"中的听写菜单已授权. 点入文本框后轻点麦克风, 由前台应用的"编辑"菜单开始或停止听写. |
| 点按快捷键 | 若前台应用没有听写菜单, 将按键设为与系统或输入法相同的语音快捷键. 每次点按发送一次组合键. |
| 按住说话 | 适合使用长按触发的输入法. 按下麦克风开始, 松手结束. 切换应用或达到 60 秒时自动释放. |

语音的识别语言、麦克风权限和处理方式由 macOS 或所选输入法管理. PianoPill 不录音, 不记录输入内容, 不读取剪贴板, 不监听全局按键. 它仅保存界面偏好、面板位置、输入源选择和语音快捷键.

### 键盘与编辑

- 拖动胶囊左侧圆点或键盘顶栏可移动面板. 在顶栏切换完整和分体键盘. 从菜单栏可显示、隐藏或复位胶囊, 在设置中可选三档尺寸.
- 轻点 Shift 或 Cmd 作用于下一个按键. 按住空格后滑动移动光标, 按住退格可连续删除.
- 从胶囊右侧圆形键快速滑向全选、复制、粘贴、行尾、撤销、重做、回车或退格, 松手执行. 滑回中心可取消.

## English

PianoPill is a native Swift on-screen keyboard for arm64 devices running macOS 14 or later. Tap **Keyboard** on the floating pill to type, or **Voice** to use Dictation or your input method's voice shortcut. The pill and keyboard use nonactivating panels to keep focus in your editor.

<img src="docs/images/pill-en.png" alt="Floating pill with a drag handle, Keyboard, Voice and an edit wheel" width="194">

![Split keyboard with the English interface](docs/images/keyboard-en.png)

### First use

1. Obtain the DMG and SHA-256 checksum from the same trusted build. Follow [Installation and verification](docs/ReleaseNotes.md), drag PianoPill to Applications and launch it. Both the app and disk image are ad hoc signed and have no Apple notarization.
2. In the menu bar, open **PianoPill > Settings & Access > Access** and click **Request Access**. Enable PianoPill in **System Settings > Privacy & Security > Accessibility**, then return and click **Check Again**. Recheck access after moving or updating the app.
3. Focus a blank text field in an app such as TextEdit and tap **Keyboard**. Tap **EN** and type `piano`. Tap **中** and type `nihao` with Simplified Pinyin. Press Space when 你好 is highlighted. You can also use numbers to choose candidates and `-` or `=` to change pages. Candidate behavior depends on your input method.
4. In **Settings & Access > Input Sources**, assign an enabled input source to each language key. Automatic keeps a matching source, then prefers Simplified Pinyin or ABC. Add a missing source in **System Settings > Keyboard > Text Input > Edit** and refresh the list in PianoPill.

**General** lets you follow the system language or choose Simplified Chinese or English. The interface language is independent of the keyboard. Only **中** and **EN** request input source changes.

### Voice input

| Settings & Access > Voice | How to use it |
| --- | --- |
| System Dictation | Enable Dictation under Keyboard in System Settings and check Dictation menu access. Focus a text field and tap the mic to start or stop Dictation through the active app's Edit menu. |
| Tap Shortcut | If the app has no Dictation menu, match the voice shortcut configured in macOS or your input method. Each tap sends one shortcut. |
| Push to Talk | For input methods that require a held key, press the mic to talk and release to finish. Switching apps or reaching 60 seconds releases the shortcut. |

macOS or your input method manages speech recognition, language and microphone access. PianoPill does not record audio, log typing, read the clipboard or monitor global keystrokes. It saves interface preferences, the pill position, input source choices and the voice shortcut.

### Keyboard and editing

- Drag the dots on the pill or the keyboard header to reposition the panels. Switch between full and split layouts in the header. Use the menu bar to show, hide or reset the pill. Settings offers three sizes.
- Tap Shift or Cmd to modify the next key. Hold and slide on Space to move the cursor. Hold Delete to repeat.
- Swipe from the round button to Select All, Copy, Paste, Line End, Undo, Redo, Return or Delete. Release to perform the action or slide back to the center to cancel.

## Build

在 Apple Silicon Mac 上使用 Xcode 26 或更新版本. 仓库包含共享 Scheme, 可直接打开 `PianoPill.xcodeproj` 或在仓库根目录运行以下命令.

Use Xcode 26 or later on an Apple Silicon Mac. Open `PianoPill.xcodeproj` and select the shared scheme, or run these commands from the repository root.

```sh
xcodebuild test -project PianoPill.xcodeproj -scheme PianoPill \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$PWD/.build/DerivedData" -parallel-testing-enabled NO \
  CODE_SIGN_IDENTITY=- ARCHS=arm64
./scripts/package.sh
```

`dist/` 包含应用、DMG 和对应的 `.dmg.sha256`. [GitHub Actions](.github/workflows/ci.yml) 在拉取请求和 `main` 推送时测试并生成 `PianoPill-arm64` 构建产物. 只有推送与应用版本匹配的 `vX.Y.Z` 标签时才会创建带[双语说明](docs/ReleaseNotes.md)的 GitHub Release.

The app, DMG and matching `.dmg.sha256` appear in `dist/`. [GitHub Actions](.github/workflows/ci.yml) tests pull requests and pushes to `main` and uploads the `PianoPill-arm64` artifact. Only a pushed `vX.Y.Z` tag matching the app version creates a GitHub Release with [bilingual notes](docs/ReleaseNotes.md).

[MIT License](LICENSE)
