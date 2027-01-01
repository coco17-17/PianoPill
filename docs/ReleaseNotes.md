# PianoPill 0.1.0

## SHA-256

在同一次构建的 DMG 和校验文件所在目录运行. 结果应为 `OK`, 否则请停止安装.

Run this in the folder containing both files from the same build. Stop if the result is not `OK`.

```sh
shasum -a 256 -c PianoPill-0.1.0-arm64.dmg.sha256
```

## 简体中文

适用于运行 macOS 14 或更高版本的 Apple Silicon Mac. 界面支持简体中文和英文.

- 默认显示一条浅色侧边条. 轻点或轻滑打开键盘、剪贴板历史和八个编辑快捷键. 长按后拖动可以换边. 在菜单底部切换深浅主题, 深色侧边条中央有一颗浅色圆点.
- 点入可编辑的文本框自动弹出键盘, 支持访达搜索、系统设置搜索和聚焦. 已识别的密码框和只读控件不触发. 也可手动打开完整或分体键盘.
- 26 键布局优先使用已启用的简体拼音. 点语音旁的 **中 / EN** 切换到英文, 再点切回中文. 底排依次有 Control, Option, Command 和空格.
- 在 **系统设置 > 键盘** 启用听写. 点 **语音** 后, 琥珀色表示等待确认. 按钮变蓝并显示声波时开始说话, 再点 **停止** 结束听写. 也可配置输入法语音快捷键. PianoPill 不录音.
- 剪贴板历史默认关闭. 开启后读取当前和之后复制的文本, 关闭面板后继续记录. 最近 30 条仅保存在内存, 可单删、清空或停用. 退出清空. 未标记的敏感文本也可能被记录.
- 从应用程序目录首次运行时注册登录项, 可在 **常规** 中关闭. 登录前的密码输入请在 **系统设置 > 锁屏 > 无障碍选项** 启用系统无障碍键盘.

### 安装与验证

1. 从可信来源取得 `PianoPill-0.1.0-arm64.dmg` 和配套的 `.dmg.sha256`. 按文首命令校验. 相同版本号的不同构建可能有不同的校验值.
2. 打开镜像, 将蓝色键盘图标的 `PianoPill.app` 拖入 `Applications`. 弹出镜像后从应用程序目录启动. 镜像卷的图标下方有银色驱动器, 用来区分应用和安装盘.
3. 点菜单栏的键盘图标, 选择 **设置与权限 > 权限 > 打开系统设置**. 在 **隐私与安全性** 中进入向导标出的项目, 用 **定位当前应用** 核对路径. 点 `+` 添加应用并打开开关. 返回后自动检查, 也可点 **重新检查**.
4. 键盘输入与自动弹出、系统听写分开检查. 按 App 授权时还需选择目标 App. 更新后可能需要重新授权. 授权成功后, 请回到原文本框重新输入.

应用和镜像均使用 ad hoc 签名, 未经 Apple 公证. 校验和与签名可以检查完整性, 无法确认发布者身份. 如果 macOS 阻止打开, 先核实来源和完整性, 再参考 [Apple 的安全打开说明](https://support.apple.com/zh-cn/102445).

## English

For Apple silicon Macs running macOS 14 or later. The interface supports Simplified Chinese and English.

- Start with a light edge handle. Tap or swipe to reach the keyboard, clipboard history and eight editing shortcuts. Hold and drag to change sides. Switch themes at the bottom of the menu. A small pale dot marks the dark handle.
- The keyboard opens for editable fields, including search in Finder, System Settings and Spotlight. Recognized password and read-only controls are skipped. You can also open a full or split keyboard manually.
- The 26-key layout prefers the enabled Pinyin - Simplified input source. Tap **中 / EN** beside Voice to switch to English and back. Control, Option, Command and Space are on the bottom row.
- Enable Dictation in **System Settings > Keyboard**. Tap **Voice**. Amber means waiting for confirmation. Speak when the button turns blue and shows a waveform. Tap **Stop** to finish. You can also configure your input method’s voice shortcut. PianoPill does not record audio.
- Clipboard History is off by default. Turning it on reads the current clipboard and later copies, even while the panel is closed. Up to 30 plain text items stay in memory until you quit. Delete one, clear the list or stop recording. Unmarked sensitive text may appear.
- The installed app registers to open at login on its first run. Disable it under **General**. For password entry before login, turn on Accessibility Keyboard in **System Settings > Lock Screen > Accessibility Options**.

### Installation and verification

1. Get `PianoPill-0.1.0-arm64.dmg` and its matching `.dmg.sha256` from a trusted source. Run the command at the top. Different builds of the same version can have different checksums.
2. Open the image and drag `PianoPill.app` into `Applications`. Eject the image and launch the installed copy. The blue keyboard marks the app. A silver drive below it identifies the mounted installer.
3. Click the keyboard icon in the menu bar and choose **Settings & Access > Access > Open System Settings**. Under **Privacy & Security**, open the pane named in the guide. Use **Show in Finder** to locate the running copy, add it with `+` and turn it on. Return for an automatic check or click **Check Again**.
4. Keyboard input is checked separately from auto-show and Dictation. Select the target apps if your system offers per-app access. Updates may require fresh authorization. Return to the original field and retry any blocked input.

The app and image are ad hoc signed and have no Apple notarization. Checksums and signatures can verify integrity but cannot establish publisher identity. If macOS blocks launch, verify the source and integrity first, then consult [Apple's guide to opening apps safely](https://support.apple.com/en-us/102445).

## 可选操作, 移除隔离属性 / Optional removal of the quarantine attribute

仅适用于已安装在 `/Applications` 的可信副本. 先确认来源并核对 DMG 的 SHA-256. 下方命令仅在签名验证成功后删除该副本的隔离属性, 会跳过相应的首次打开检查. 这一步不会授予键盘或听写权限. 安装包和应用不会自动执行这条命令.

Use this only for a trusted copy installed in `/Applications` after checking the source and DMG checksum. The command removes that copy's quarantine attribute only if signature verification succeeds. This skips the associated first-open check. Keyboard and Dictation access still require separate setup. Neither the installer nor the app runs this command.

```sh
codesign --verify --deep --strict /Applications/PianoPill.app && xattr -d com.apple.quarantine /Applications/PianoPill.app
```
