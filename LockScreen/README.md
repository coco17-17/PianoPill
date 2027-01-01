# PianoPill 锁屏键盘助手

助手单独安装在当前用户的 macOS 会话中, 不替换已授权的 PianoPill. 锁屏亮着时, 助手打开 macOS 无障碍键盘. 熄屏或解锁后, 助手恢复原设置, 只退出自己启动的键盘. 桌面继续使用 PianoPill.

## 使用

1. 在 **系统设置 > 无障碍 > 键盘** 中点无障碍键盘旁的详情按钮, 关闭 **闲置一段时间后淡化面板**. 将桌面的无障碍键盘开关保持关闭.
2. 在 **系统设置 > 锁屏 > 无障碍选项** 单独打开 **无障碍键盘**. 开机首次登录前由 macOS 处理, 此时用户助手尚未运行. 参见 [Apple 登录窗口说明](https://support.apple.com/zh-cn/guide/mac-help/mchlaa57f797/27/mac/27).
3. 在已登录的平板上解压独立安装包. 在解压目录内以当前用户运行下列命令. 不要用 sudo.

```sh
./manage.sh install
```

按 Control+Command+Q 锁屏, 测试触屏输入, 熄屏后再亮屏复测. 解锁后系统键盘应收起. 首次测试时保留其他解锁方式. 若桌面已启用系统键盘, 或切换控制、停留正在运行, 助手会保留已有设置.

## 查看状态与卸载

```sh
launchctl print "gui/$(id -u)/io.pianopill.LockKeyboard"
```

需要卸载时, 在已解锁的桌面进入解压目录运行以下命令. 这会移除助手和它的用户登录项. 你在系统设置中选择的淡化与首次登录选项会保留.

```sh
./manage.sh uninstall
```

## 开发与限制

在 Apple Silicon 开发机的仓库根目录运行. 测试使用模拟服务, 不修改开发机的系统设置.

```sh
mkdir -p .build/lock
swiftc -parse-as-library LockScreen/LockScreenKeyboard.swift LockScreen/Tests.swift -o .build/lock/tests
.build/lock/tests
swiftc -swift-version 5 -strict-concurrency=complete -Osize -parse-as-library LockScreen/Agent.swift LockScreen/LockScreenKeyboard.swift -o .build/lock/PianoPillLockKeyboard
codesign --force --sign - --timestamp=none --identifier io.pianopill.LockKeyboard .build/lock/PianoPillLockKeyboard
cp LockScreen/manage.sh LockScreen/README.md .build/lock/
```

该助手使用 macOS 27.3 上验证过的会话标记和系统偏好键, 这些细节可能随系统版本变化. 它只在当前用户的 Aqua 会话启动, 不接收按键、读取密码框或向锁屏发送输入. 无法用助手验证 FileVault 预启动界面. 如助手异常退出后桌面仍有系统键盘, 可在 **系统设置 > 无障碍 > 键盘** 中关闭它.
