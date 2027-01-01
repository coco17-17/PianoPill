## 中文

PianoPill 是一款原生 Swift 屏幕键盘, 适用于 macOS 14 及以上版本的 arm64 设备.

- 点入文本框, 轻点悬浮胶囊上的"键盘". 用"中"和"EN"切换已经启用的中文和英文输入法. 拼音组词、候选和上屏由所选输入法处理.
- 点麦克风调用前台应用的系统听写菜单. 若应用不提供听写菜单, 可在"设置与权限 > 语音"中配置系统或输入法的点按快捷键或按住说话. 按住说话单次最长 60 秒. PianoPill 不录音.
- 在完整键盘和分体键盘之间切换, 拖动顶栏调整位置. 按住空格后滑动可移动光标, 轻点 Shift 或 Cmd 可修饰下一个按键.
- 拖动左侧圆点移动胶囊, 从右侧圆形键滑出编辑轮盘. 支持三档胶囊尺寸, 界面可跟随系统或手动切换简体中文与英文.

### 安装与验证

1. 从可信的本项目发布页下载同一版本的 `.dmg` 和 `.dmg.sha256`, 将两者放在同一空目录中. 在该目录运行下方的 SHA-256 校验命令. 结果应为 `OK`, 失败时请停止安装.
2. 打开镜像, 将 `PianoPill.app` 拖入 `Applications`, 弹出镜像, 再从应用程序目录启动. 在菜单栏的"设置与权限 > 权限"中请求发送键盘事件的权限. 使用听写菜单还需辅助功能权限, 并在系统设置的"键盘"中开启听写. 更新后请复查权限.
3. 应用和镜像使用匿名签名 (ad hoc), 未经 Apple 公证. 签名校验可检查完整性, 无法证明发布者身份. 如果 macOS 阻止打开, 仅在你信任来源且已核对 SHA-256 后, 才考虑手动运行下方的可选命令. 它在验签成功后移除该应用的隔离属性, 会跳过相应的首次打开检查.

## English

PianoPill is a native Swift on-screen keyboard for arm64 devices running macOS 14 or later.

- Focus a text field and tap Keyboard on the floating pill. Use 中 and EN to switch between enabled Chinese and English input sources. Your input method handles Pinyin composition, candidates and text insertion.
- Tap the mic to use the active app's Dictation menu. If the app has no such menu, match the system or input method shortcut in Settings & Access > Voice. Choose Tap Shortcut or Push to Talk. Each hold lasts up to 60 seconds. PianoPill does not record audio.
- Switch between full and split layouts. Drag the header to move the keyboard. Hold and slide on Space to move the cursor. Tap Shift or Cmd to modify the next key.
- Drag the dots to move the pill or swipe from the round button to edit. Choose from three pill sizes and use the system language, Simplified Chinese or English.

### Installation and verification

1. Download the matching `.dmg` and `.dmg.sha256` from a trusted release of this project. Place both files in an otherwise empty folder and run the SHA-256 check below from that folder. Stop if the result is not `OK`.
2. Open the image, drag `PianoPill.app` into `Applications`, eject the image and launch the installed app. Request keyboard event access in Settings & Access > Access. For the Dictation menu, grant Accessibility access and enable Dictation under Keyboard in System Settings. Check access again after updating.
3. Both the app and the disk image use ad hoc signatures and have no Apple notarization. Signature verification checks integrity but cannot identify the publisher. If macOS blocks launch, consider the optional command below only after you trust the source and verify the SHA-256 checksum. It removes the app's quarantine attribute after signature verification, bypassing the associated first-launch check.

### 校验镜像 / Verify the disk image

```sh
shasum -a 256 -c PianoPill-*-arm64.dmg.sha256
```

### 可选手动操作 / Optional manual step

```sh
codesign --verify --deep --strict /Applications/PianoPill.app && xattr -d com.apple.quarantine /Applications/PianoPill.app
```
