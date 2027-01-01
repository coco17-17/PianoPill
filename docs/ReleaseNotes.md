# PianoPill 0.1.1

## 简体中文

本次新增独立的锁屏键盘助手. 如果桌面上的 PianoPill 已经获得授权, 只需安装助手 ZIP, 可以保留原来的桌面应用和权限.

| 下载文件 | 用途 |
| --- | --- |
| [PianoPill-0.1.1-arm64.dmg](https://github.com/coco17-17/PianoPill/releases/download/v0.1.1/PianoPill-0.1.1-arm64.dmg) | 桌面主程序. 将 `PianoPill.app` 拖入应用程序目录. 更新后可能需要重新授权. |
| [PianoPillLockKeyboard-0.1.1-arm64.zip](https://github.com/coco17-17/PianoPill/releases/download/v0.1.1/PianoPillLockKeyboard-0.1.1-arm64.zip) | 独立助手、安装脚本、说明和许可证. 由当前用户单独安装. |

### 锁屏键盘

1. 在 **系统设置 > 无障碍 > 键盘** 中打开无障碍键盘的详情, 关闭 **闲置一段时间后淡化面板**. 桌面使用 PianoPill 时, 保持系统无障碍键盘关闭.
2. 在 **系统设置 > 锁屏 > 无障碍选项** 中单独启用 **无障碍键盘**, 供开机首次登录使用. 助手在用户登录后启动.
3. 校验 ZIP 后解压, 在解压目录中以当前用户运行 `./manage.sh install`. 已安装旧版助手时, 先在解锁状态运行 `./manage.sh uninstall`. 不要使用 sudo.
4. 按 Control+Command+Q 锁屏测试. 助手在锁屏亮起时打开系统键盘, 熄屏或解锁后恢复原设置. 它不接收按键或读取密码框.

在 Xiaomi Pad 8 Pro 的 macOS 27.3 上已验证触屏输入密码解锁和唤醒后重新显示键盘. 本轮未重启验证首次登录. [助手说明](https://github.com/coco17-17/PianoPill/blob/v0.1.1/LockScreen/README.md) · [验证记录](https://github.com/coco17-17/PianoPill/blob/v0.1.1/docs/Verification.md)

## SHA-256

下载所选安装包和同名的 `.sha256` 文件, 放在同一目录, 运行对应的一行命令. 结果应为 `OK`. 应用、镜像和助手程序使用 ad hoc 签名, 未经 Apple 公证.

Download the matching `.sha256` file alongside your chosen package. Run the corresponding command and check for `OK`. The app, disk image and helper executable are ad hoc signed and have no Apple notarization.

```sh
shasum -a 256 -c PianoPill-0.1.1-arm64.dmg.sha256
shasum -a 256 -c PianoPillLockKeyboard-0.1.1-arm64.zip.sha256
```

## English

This release adds a standalone lock screen keyboard helper for Apple silicon. If your desktop copy of PianoPill already has the permissions it needs, install just the helper ZIP to keep that copy and its permissions.

- **Desktop app**. Open the DMG and drag `PianoPill.app` into Applications. An update may require fresh authorization.
- **Lock screen helper**. In **System Settings > Accessibility > Keyboard**, open Accessibility Keyboard options and turn off **Fade panel after inactivity**. Keep the desktop Accessibility Keyboard off when using PianoPill.
- **First login after startup**. Enable **Accessibility Keyboard** separately in **System Settings > Lock Screen > Accessibility Options**. The helper starts after sign-in.
- **Install**. Verify and extract the ZIP. In the extracted folder, run `./manage.sh install` as the signed-in user without sudo. To replace an earlier helper, run `./manage.sh uninstall` first from an unlocked desktop.

Press Control+Command+Q to test. The helper opens the macOS keyboard when the locked screen wakes and restores the previous setting on display sleep or unlock. It does not receive keystrokes or read password fields. Touch password entry and wake were tested on a Xiaomi Pad 8 Pro running macOS 27.3. First login after reboot was not retested.
