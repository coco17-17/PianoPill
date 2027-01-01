# PianoPill 锁屏键盘助手

## 安装

1. 在访达中双击 ZIP 解压, 打开解压后的文件夹.
2. 双击 **PianoPill Lock Keyboard.app**, 点 **安装**. 看到安装成功提示后点 **好**. 请保留这个应用, 以后也用它卸载.
3. 在 **系统设置 > 无障碍 > 键盘** 中点无障碍键盘旁的详情按钮, 关闭 **闲置一段时间后淡化面板**. 使用桌面版 PianoPill 时, 将桌面的系统无障碍键盘开关保持关闭.
4. 开机首次登录前由 macOS 提供键盘. 请在 **系统设置 > 锁屏 > 无障碍选项** 中单独打开 **无障碍键盘**. 参见 [Apple 登录窗口说明](https://support.apple.com/zh-cn/guide/mac-help/mchlaa57f797/27/mac/27).

助手只为当前用户安装, 登录后自动启动. 按 Control+Command+Q 锁屏测试. 屏幕亮起时, 助手打开系统无障碍键盘. 熄屏或解锁后恢复原设置. 桌面继续使用 PianoPill, 原有授权保持不变. 如果已打开系统键盘、切换控制或停留, 助手会保留现有设置.

安装工具使用 ad hoc 签名, 未经 Apple 公证. 如果首次打开受阻, 请先核实下载来源, 参阅 [Apple 的打开说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac).

首次测试请保留其他解锁方式. 助手只在用户登录后运行, 不接收按键或读取密码框, 无法控制 FileVault 预启动界面. 已在 macOS 27.3 验证锁屏输入, 其他版本的系统行为可能不同.

## 卸载或更换旧版

解锁后再次双击 **PianoPill Lock Keyboard.app**, 点 **卸载**. 助手和它的登录项会被移除, 桌面版 PianoPill 和你在系统设置中选择的选项会保留.

如果已丢弃安装工具, 重新下载并解压即可. 工具能识别旧版安装. 要更新助手, 先点 **卸载**, 再双击打开并点 **安装**.

## English

Double-click the ZIP in Finder. Open **PianoPill Lock Keyboard.app** in the extracted folder and click **Install**. The helper starts at login for the current user. Keep the app for removal.

The installer is ad hoc signed and has no Apple notarization. If macOS blocks it, verify the source and consult [Apple's guide](https://support.apple.com/guide/mac-help/mh40616/mac). Keep another way to unlock available for the first test. The helper does not run at the FileVault preboot screen.

Turn off **Fade panel after inactivity** in Accessibility Keyboard options. Keep the desktop Accessibility Keyboard off when using PianoPill. For the first login after startup, separately enable **Accessibility Keyboard** in **System Settings > Lock Screen > Accessibility Options**.

Press Control+Command+Q to test. The helper displays the macOS keyboard on the locked screen and restores your settings on sleep or unlock. To remove it, open the same app again and click **Uninstall**. To replace an earlier helper, uninstall it first, then reopen the app and click **Install**.
