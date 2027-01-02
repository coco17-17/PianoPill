# PianoPill 0.1.2

## 简体中文

**[下载桌面版 DMG](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg)** · [SHA-256](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg.sha256) · macOS 14+ · arm64

修复虚拟键盘使用 Shift 后误报 "请先松开实体键盘上对应的按键" 并阻止后续输入的问题. 现在点一次 Shift 再点 a, 可以输入大写 A, 下一次点 a 会恢复小写. 输入冒号后也可以直接接着输入两个斜杠, 得到 `://`.

退出旧版 PianoPill, 打开 DMG, 将 PianoPill.app 拖到原安装位置并替换, 然后重新打开. 如系统提示, 请在系统设置中重新授权.

**[锁屏键盘助手图形版 ZIP](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPillLockKeyboard-0.1.2-GUI-arm64.zip)** · [SHA-256](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPillLockKeyboard-0.1.2-GUI-arm64.zip.sha256)

助手是可选组件, 已安装的用户无需重装. 解压后双击 **PianoPill Lock Keyboard.app** 即可安装或卸载. [查看锁屏设置和测试步骤](https://github.com/coco17-17/PianoPill/blob/v0.1.2/LockScreen/README.md).

两个安装包均使用 ad hoc 签名, 未经 Apple 公证. 如果首次打开受阻, 请先核实下载来源, 参阅 [Apple 的打开说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac).

## English

**[Download the desktop DMG](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg)** · [SHA-256](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg.sha256) · macOS 14+ · arm64

Fixed a false physical-key warning that could block typing after using Shift on the on-screen keyboard. Tap Shift and then a to enter A. Tap a again to enter a lowercase letter. You can also type a colon followed immediately by two slashes to enter `://`.

Quit PianoPill, open the DMG, replace PianoPill.app in its original location and reopen it. Grant access again in System Settings if prompted.

**[Optional lock screen helper GUI ZIP](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPillLockKeyboard-0.1.2-GUI-arm64.zip)** · [SHA-256](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPillLockKeyboard-0.1.2-GUI-arm64.zip.sha256)

Existing helper installations can stay in place. To install or remove the helper, extract the ZIP and double-click **PianoPill Lock Keyboard.app**. [See setup and testing instructions](https://github.com/coco17-17/PianoPill/blob/v0.1.2/LockScreen/README.md).

Both packages are ad hoc signed and have no Apple notarization. If macOS blocks the installer, verify the source and consult [Apple's guide](https://support.apple.com/guide/mac-help/mh40616/mac).
