# PianoPill 0.1.1

## 简体中文

**[下载锁屏键盘助手图形版 ZIP](https://github.com/coco17-17/PianoPill/releases/download/v0.1.1/PianoPillLockKeyboard-0.1.1-GUI-arm64.zip)** · [SHA-256](https://github.com/coco17-17/PianoPill/releases/download/v0.1.1/PianoPillLockKeyboard-0.1.1-GUI-arm64.zip.sha256)

在访达中双击即可安装或卸载, 无需使用终端. 助手只为当前用户安装. 已授权的桌面版 PianoPill 可以继续使用.

1. **安装**. 双击 ZIP 解压, 打开文件夹, 双击 **PianoPill Lock Keyboard.app**, 点 **安装**. 请保留这个应用.
2. **测试**. 在 **系统设置 > 无障碍 > 键盘** 中打开无障碍键盘的详情, 关闭 **闲置一段时间后淡化面板**. 使用 PianoPill 时保持桌面的系统无障碍键盘关闭. 按 Control+Command+Q 锁屏, 屏幕亮起时助手会打开系统键盘, 熄屏或解锁后恢复原设置.
3. **卸载**. 解锁后再次双击同一个应用, 点 **卸载**. 它也能识别原版助手. 已经正常使用的用户无需重装.

**首次登录**. 助手在登录后启动. 开机登录窗口的键盘由 macOS 提供, 请在 **系统设置 > 锁屏 > 无障碍选项** 中单独启用 **无障碍键盘**. 已在 Xiaomi Pad 8 Pro 上验证触屏输入密码解锁和唤醒后重新显示键盘, 未重启验证首次登录.

### 其他下载

- [桌面版 DMG](https://github.com/coco17-17/PianoPill/releases/download/v0.1.1/PianoPill-0.1.1-arm64.dmg). 打开后将 `PianoPill.app` 拖入应用程序目录. 更新桌面版可能需要重新授权.
- [原版助手 ZIP](https://github.com/coco17-17/PianoPill/releases/download/v0.1.1/PianoPillLockKeyboard-0.1.1-arm64.zip). 保留原文件及校验值. 需要双击安装和卸载时请下载文件名带 `GUI` 的图形版.

图形版是追加附件, 对应[源代码 5ffe8e2](https://github.com/coco17-17/PianoPill/commit/5ffe8e257baab6617e4c3a5672d30466106cbb58). [助手说明](https://github.com/coco17-17/PianoPill/blob/5ffe8e257baab6617e4c3a5672d30466106cbb58/LockScreen/README.md) · [验证记录](https://github.com/coco17-17/PianoPill/blob/main/docs/Verification.md)

## SHA-256

每个安装包都提供同名的 `.sha256` 文件, 可用于核对下载文件的 SHA-256 值. 各安装包使用 ad hoc 签名, 未经 Apple 公证. 如果首次打开受阻, 请先核实下载来源, 参阅 [Apple 的打开说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac).

## English

[Download the lock screen helper GUI ZIP](https://github.com/coco17-17/PianoPill/releases/download/v0.1.1/PianoPillLockKeyboard-0.1.1-GUI-arm64.zip). The original ZIP and desktop DMG are unchanged. You can keep your authorized copy of PianoPill and any working installation of the helper.

- **Install**. Extract the ZIP in Finder, double-click **PianoPill Lock Keyboard.app** and click **Install**. Keep this app for removal.
- **Test**. Turn off **Fade panel after inactivity** in Accessibility Keyboard options. Keep the desktop Accessibility Keyboard off when using PianoPill. Press Control+Command+Q to test. The helper shows the system keyboard on the locked screen and restores your settings on display sleep or unlock.
- **Uninstall**. Open the same app again and click **Uninstall**. This also works with the original helper. Neither operation requires Terminal.
- **First login after startup**. Enable **Accessibility Keyboard** separately in **System Settings > Lock Screen > Accessibility Options**. The helper starts after sign-in. Touch password entry and wake were tested on a Xiaomi Pad 8 Pro. First login after reboot was not retested.

Each package has a matching `.sha256` checksum. The software is ad hoc signed and has no Apple notarization. If macOS blocks the installer, verify the source and consult [Apple's guide](https://support.apple.com/guide/mac-help/mh40616/mac).
