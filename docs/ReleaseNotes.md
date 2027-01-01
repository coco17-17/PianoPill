# PianoPill 0.1.0

## 简体中文

适用于运行 macOS 14 或更高版本的 Apple Silicon Mac. 界面支持简体中文和英文.

- 默认显示一条浅色侧边条. 轻点或轻滑打开键盘、剪贴板历史和八个编辑快捷键. 长按后拖动可以换边. 在菜单底部切换深浅主题, 深色侧边条中央有一颗浅色圆点.
- 点入可编辑的文本框自动弹出键盘, 支持访达搜索、系统设置搜索和聚焦. 已识别的密码框和只读控件不触发. 也可手动打开完整或分体键盘.
- 26 键布局优先使用已启用的简体拼音. 点语音旁的 **中 / EN** 切换到英文, 再点切回中文. 底排依次有 Control, Option, Command 和空格.
- 在 **系统设置 > 键盘** 启用听写. 点 **语音** 后, 琥珀色表示等待确认. 按钮变蓝并显示声波时开始说话, 再点 **停止** 结束听写. 也可配置输入法语音快捷键. PianoPill 不录音.
- 剪贴板历史默认关闭. 开启后读取当前和之后复制的文本, 关闭面板后继续记录. 最近 30 条仅保存在内存, 可单删、清空或停用. 退出清空. 未标记的敏感文本也可能被记录.
- 从应用程序目录首次运行时注册登录项, 可在 **常规** 中关闭. 登录前的密码输入请在 **系统设置 > 锁屏 > 无障碍选项** 启用系统无障碍键盘.

### 安装与验证

1. 从可信构建取得同一版本的 `.dmg` 和 `.dmg.sha256`, 放在同一个空目录中. 在该目录运行下方的 SHA-256 校验命令, 结果应为 `OK`. 若校验失败, 请停止安装.
2. 打开镜像, 将 `PianoPill.app` 拖入 `Applications`, 弹出镜像后从应用程序目录启动. 在菜单栏选择 **PianoPill > 设置与权限 > 权限 > 打开系统设置**. 在 **隐私与安全性** 中进入向导标出的项目, 点 `+` 添加此应用并打开开关. 用 **定位当前应用** 核对路径. 返回后自动检查, 也可点 **重新检查**. 支持按 App 授权的系统还需选择目标 App.
3. 应用与镜像使用 ad hoc 匿名签名, 未经 Apple 公证. 验签可以检查文件完整性, 无法确认发布者身份. 更新可能需要重新授权. 如果 macOS 阻止打开, 仅在信任来源并核对校验和后考虑下方的可选命令. 它在验签成功后移除已安装应用的隔离属性, 会跳过相应的首次打开检查. 它不会授予输入或听写权限.

## English

For Apple silicon Macs running macOS 14 or later. The interface supports Simplified Chinese and English.

- Start with a light edge handle. Tap or swipe to reach the keyboard, clipboard history and eight editing shortcuts. Hold and drag to change sides. Switch themes at the bottom of the menu. A small pale dot marks the dark handle.
- The keyboard opens for editable fields, including search in Finder, System Settings and Spotlight. Recognized password and read-only controls are skipped. You can also open a full or split keyboard manually.
- The 26-key layout prefers the enabled Pinyin - Simplified input source. Tap **中 / EN** beside Voice to switch to English and back. Control, Option, Command and Space are on the bottom row.
- Enable Dictation in **System Settings > Keyboard**. Tap **Voice**. Amber means waiting for confirmation. Speak when the button turns blue and shows a waveform. Tap **Stop** to finish. You can also configure your input method’s voice shortcut. PianoPill does not record audio.
- Clipboard History is off by default. Turning it on reads the current clipboard and later copies, even while the panel is closed. Up to 30 plain text items stay in memory until you quit. Delete one, clear the list or stop recording. Unmarked sensitive text may appear.
- The installed app registers to open at login on its first run. Disable it under **General**. For password entry before login, turn on Accessibility Keyboard in **System Settings > Lock Screen > Accessibility Options**.

### Installation and verification

1. Put the matching `.dmg` and `.dmg.sha256` from a trusted build in an otherwise empty folder. Run the SHA-256 check below from that folder. Stop if it does not report `OK`.
2. Drag `PianoPill.app` from the image into `Applications`, eject the image and launch the installed copy. Choose **PianoPill > Settings & Access > Access > Open System Settings** from the menu bar. Under **Privacy & Security**, open the pane named in the guide. Click `+` to add the app and turn it on. **Show in Finder** locates the exact copy. Access is checked on return or when you select **Check Again**. Select the target apps if your system offers per-app access.
3. The app and image use ad hoc signatures and have no Apple notarization. Verification checks integrity but cannot establish publisher identity. Updates may require fresh authorization. If macOS blocks launch, consider the optional command below only after confirming the source and checksum. It removes the installed app’s quarantine attribute after signature verification, bypassing the associated first-launch check. It does not grant typing or Dictation access.

### 校验镜像 / Verify the disk image

```sh
shasum -a 256 -c PianoPill-*-arm64.dmg.sha256
```

### 可选手动操作 / Optional manual step

```sh
codesign --verify --deep --strict /Applications/PianoPill.app && xattr -d com.apple.quarantine /Applications/PianoPill.app
```
