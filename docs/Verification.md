# 验证记录 / Verification

## PianoPill 0.1.2 (3)

arm64 · [`4662e7a`](https://github.com/coco17-17/PianoPill/commit/4662e7aeb15443a0cd6668f8d505ce66b7c3565f) · [GitHub Actions](https://github.com/coco17-17/PianoPill/actions/runs/53267704238) · [Release](https://github.com/coco17-17/PianoPill/releases/tag/v0.1.2)

| 项目 / Check | 结果 / Result |
| --- | --- |
| XCTest | 本地 100 项通过, 0 项失败. 新增用例覆盖输入冒号后继续输入斜杠, 以及保留按住的实体右 Shift. / All 100 local tests passed. New cases cover a slash after a shifted colon and a physical right Shift held across a shortcut. |
| 发布包 / Release assets | 重新下载 DMG 和图形版 ZIP, 两份 SHA-256 匹配. 挂载镜像并解压 ZIP 后核对了应用、安装器和助手签名. 桌面应用和安装器均为 arm64 0.1.2 (3), 图标与仓库资源一致. / Both downloads matched their checksums. Signatures passed for the app, installer and helper. The app and installer were arm64 0.1.2 (3). The icons matched the repository assets. |

在 Pad 上用 USB 指针点击分体虚拟键盘, 输入到独立的空白测试框. 旧版 0.1.0 输入 `aA` 后, Shift 仍显示按下. 同一设备安装本地构建的 0.1.2 后, 两轮分别得到 `aAa://bBb` 和 `https://aAab://`. 每次输入大写字母和冒号后, 在下一次点击前读取的 Shift 状态均为松开.

On the Pad, a USB pointer clicked the split on-screen keyboard in an isolated text field. Version 0.1.0 left Shift down after `aA`. A local 0.1.2 build on the same device produced `aAa://bBb` and `https://aAab://` in two runs. After every capital letter and colon, Shift was up before the next click.

## SHA-256

在同一目录保存安装包和对应的 `.sha256` 文件. 在该目录中运行对应命令, 结果应为 `OK`. / Save the package and matching checksum side by side. Run the corresponding command in that folder and look for `OK`.

**DMG**

```sh
shasum -a 256 --check --strict PianoPill-0.1.2-arm64.dmg.sha256
```

**GUI ZIP**

```sh
shasum -a 256 --check --strict PianoPillLockKeyboard-0.1.2-GUI-arm64.zip.sha256
```

## 历史记录 / Earlier builds

PianoPill 0.1.0 (1) · arm64 · [`ede0b44`](https://github.com/coco17-17/PianoPill/commit/ede0b44b3a29ce94bc511677b4d2ed1761f06a8b) · 2027-01-01

## 本地验证 / Local checks

macOS 27.3.1 (26C91) · Xcode 27.3 (27C47) · Swift 5 · `SWIFT_STRICT_CONCURRENCY = complete`

| 项目 / Check | 结果 / Result |
| --- | --- |
| XCTest | 98 项通过, 0 项失败, 0 项跳过. / 98 passed, 0 failed, 0 skipped. |
| AppKit / SwiftUI | 中英文各生成 5 张视图截图, 复跑后文件校验值一致. / Five screenshots per language. Repeated renders matched byte for byte. |
| 图标 / Icons | 应用和安装盘各含 16, 32, 128, 256, 512 pt 的 1x 和 2x 图标. / Both icon sets contain ten representations, from 16 to 1024 pixels. |
| Release / DMG | 应用和镜像均通过 ad hoc 验签. 镜像校验、SHA-256、只读挂载后的应用验签和 `/Applications` 链接检查通过. / Verified both signatures, disk image integrity, checksum, enclosed app on a read-only mount and the Applications link. |
| Finder | 用 `NSWorkspace` 回读图标. 安装盘与本地 DMG 一致, 盘内应用与独立应用一致. / The mounted volume matched the local DMG file icon. The enclosed app matched the standalone app. |

本地 DMG 文件的自定义图标保存在 Finder 元数据中. 下载或复制后文件可能显示系统默认图标. 挂载卷图标保存在镜像内的 `.VolumeIcon.icns`, 打包时会核对文件内容和自定义图标标记.

The local DMG file icon uses Finder metadata that may be lost in transit. The volume icon travels inside the image. Packaging verifies both `.VolumeIcon.icns` and the volume's custom icon flag.

## Pad 实测 / Device results

Xiaomi Pad 8 Pro · macOS 27.3 (26C5035r) · arm64

| 范围 / Scope | 结果 / Result |
| --- | --- |
| 独立用例 / Standalone suite | 在开发机编译, 在 Pad 上分别使用中英文界面运行. 每轮 98 个用例, 6,658 次断言, 0 次失败. 输入源、事件接收器、剪贴板和登录项使用模拟对象. / Both languages passed 98 cases and 6,658 assertions per run. The host-built runner used test doubles for input sources, event delivery, clipboard and login services. |
| 系统输入法 / Native input sources | 在独立测试窗口内用 ABC 输入 `piano`, 用简体拼音输入 `nihao` 后按空格得到"你好". 两项完全匹配, 测试结束后恢复原输入源. / A dedicated test window received `piano` through ABC and 你好 through Pinyin - Simplified with Space. Both matched, and the previous input source was restored. |
| 安装与权限 / Install and access | `ede0b44` 的本地构建安装到用户应用程序目录. 主程序与本地构建校验值一致. 向导显示打开系统设置、定位当前应用、稍后、重新检查. 手动添加并重开后, 按键和辅助访问均通过. / The user Applications copy matched the local executable. The guide offered Open System Settings, Show in Finder, Later and Check Again. Both access checks passed after manual setup and relaunch. |
| 自动显示 / Auto-show | 在 `ede0b44` 的访达和系统设置搜索框上检测到 1072 × 358 键盘和 36 × 100 侧边触控区域. / Finder and System Settings search each showed a 1072 × 358 keyboard alongside a 36 × 100 handle hit area. |
| 登录项 / Open at login | `ede0b44` 首次注册成功, 重开后状态仍为 `enabled`. 未注销、重启设备或测试登录密码. / Registration succeeded and remained enabled across an app relaunch. No sign-out, reboot or password entry was performed. |

在前一轮安装的 [`457c31a`](https://github.com/coco17-17/PianoPill/commit/457c31ac688d81a512c815331faf456ea620724c) 上, 用户确认聚焦上方可见键盘, 并确认点按语音亮起、再点熄灭并停止. 实测聚焦窗口位于第 23 层, 键盘升到第 25 层. 听写测试仅检查系统菜单状态和测试框是否出现文字, 未保存音频、转写或搜索内容.

On the preceding installed build `457c31a`, the tester confirmed the keyboard appeared above Spotlight and that tapping Voice started and stopped Dictation with matching visual feedback. The keyboard moved to layer 25 above Spotlight at layer 23. The Dictation check observed menu state and whether the blank test field received text. No audio, transcript or search text was saved.

## 独立锁屏助手 / Standalone lock screen helper

2027-01-01 · Xiaomi Pad 8 Pro · macOS 27.3 (26C5035r) · [安装与卸载](../LockScreen/README.md)

| 范围 / Scope | 观察结果 / Observations |
| --- | --- |
| 桌面 / Desktop | 原版 PianoPill 主程序的 SHA-256 保持不变. 按键、辅助功能和登录项检查均通过. / The installed PianoPill executable retained its checksum and passed event, accessibility and login item checks. |
| 隐藏设置 / Fading | 系统选项原为闲置 15 秒后淡化 100%. 在系统设置中关闭后重新打开页面核对, 闲置超过 26 秒时仍检测到 538 x 294 的系统键盘窗口. / Disabled the 100% fade after 15 seconds and reopened Settings to verify. The 538 x 294 keyboard window remained in the on-screen list after 26 seconds of inactivity. |
| 熄屏、唤醒和解锁 / Display and unlock | 熄屏后系统键盘进程退出, 唤醒到锁屏后重新打开. 返回桌面后系统键盘关闭, PianoPill 分体键盘仍在. / The system keyboard exited on display sleep and reopened on wake while locked. Back on the desktop the system keyboard was off and the split PianoPill keyboard was visible. |
| 触屏输入 / Touch input | 用户确认在平板锁屏界面看到系统键盘, 点按输入密码并成功解锁. / The user confirmed that the system keyboard appeared on the locked tablet and that tapping it to enter the password unlocked the session. |
| 首次登录 / First login | 登录窗口已启用无障碍键盘. 按用户要求保留当前桌面, 没有注销或重启, 未复测首次登录. / Accessibility Keyboard was enabled for the login window. The existing desktop session was preserved. First login after restart was not retested. |

### 图形安装工具 / Graphical installer

2027-01-02 · Apple silicon · macOS 27.3.1 (26C91)

在开发机上解压图形版 ZIP, 打开 `PianoPill Lock Keyboard.app` 并点击安装. 已核对助手文件与安装包内的可执行文件一致, 登录项有效且进程在运行. 取消卸载后再次打开仍显示卸载选项. 确认卸载后, 助手文件、登录项和运行中的服务均已移除. 另外用 v0.1.1 原版 ZIP 安装后, 也通过图形界面成功卸载. 测试未更改平板上的安装.

On the development Mac, the GUI installed the bundled executable and registered a running login agent. Cancelling removal kept the uninstall option available. Confirming removal cleared the files and service. The same GUI also removed a helper installed from the original v0.1.1 ZIP. The tablet installation was left in place.

## 实机复核 / Device checklist

先按[权限与登录](../README.md#权限与登录)完成设置, 在空白文稿中测试. Follow [Access and login](../README.en.md#access-and-login) and use a blank document.

| 操作 / Action | 预期 / Expected |
| --- | --- |
| 轻点侧边条, 再长按拖到另一边 / Tap the handle, then hold and drag to the other side | 轻点开关菜单, 拖动只改变位置. / A tap toggles the menu. A drag changes position without triggering a shortcut. |
| 选择深色, 切换分体布局, 重新启动 / Switch to dark mode and split layout, then relaunch | 主题、贴边位置和布局保留. / Theme, docked position and layout persist. |
| 依次点入文稿、访达搜索、系统设置搜索、聚焦和密码框 / Focus a document, Finder search, System Settings search, Spotlight and a password field | 自动弹出的键盘跟随支持的编辑框, 跳过密码框. / Auto-show follows supported editable controls and skips secure fields. |
| 英文布局依次点 `a`, `Shift`, `a`, `a`, `Shift`, `;`, `/`, `/`, `b` / Tap these keys on the English layout | 得到 `aAa://b`, 后续按键不再提示松开实体键. / The field reads `aAa://b` without a physical-key warning. |
| 切到英文输入 `piano`, 用侧边菜单依次全选、复制、行尾、粘贴、撤销 / Type `piano` in English, then Select All, Copy, Line End, Paste and Undo | 粘贴得到 `pianopiano`, 撤销恢复 `piano`. / Paste produces `pianopiano` and Undo restores `piano`. |
| 点 **EN**, 输入 `nihao`, 选择"你好" / Tap **EN**, type `nihao` and choose 你好 | 系统候选可选, 文稿收到中文. / The active input method inserts the chosen Chinese text. |
| 启用历史, 复制示例文字, 点选条目, 最后停用 / Enable history, copy sample text, tap an item and stop history | 点选只复制, 停用清空列表, 系统剪贴板保留. / Tapping copies without pasting. Stopping clears the list and preserves the clipboard. |
| 点语音, 等待蓝色声波, 说一句话再停止 / Tap Voice, wait for the blue waveform, speak and stop | 前台 App 完成听写. 按住说话模式下切换应用会释放快捷键. / The target app transcribes the phrase. Switching apps releases Push to Talk. |
| 旋转、缩放、切换显示器、进入全屏并睡眠唤醒 / Rotate, scale, change displays, enter full screen and wake from sleep | 面板可见, 触控命中正确, 无多余输入. / Panels remain visible and touches reach the intended keys without extra input. |
| 在常规中确认登录项, 注销后重新登录 / Check Open at login, sign out and back in | 已启用并获批准时登录后启动. 手动关闭后不会重新启用. / Approved login items start after sign-in. A manual opt-out persists. |

## Previews

在仓库根目录用 macOS 和 Xcode 运行. 第一条命令更新两套 ICNS 和对应的文档图标. 后续命令以 2x 分辨率离屏渲染应用的实际视图, 使用示例输入源、登录项和剪贴板, 不访问个人文稿. 语音 GIF 单独展示按键状态, 不包含音频.

Run at the repository root with Xcode on macOS. The first command regenerates the ICNS files and their documentation icons. The others render the production views offscreen at 2x using sample data. The separate silent GIFs illustrate voice button states.

```sh
swift scripts/render-icons.swift
mkdir -p .build
swiftc -parse-as-library scripts/render-previews.swift \
  PianoPill/App/{Diagnostics,LoginItem,Preferences}.swift \
  PianoPill/{Core,Input,UI}/*.swift -o .build/render-previews
.build/render-previews -appLanguage zh-Hans -AppleLanguages '(zh-Hans)'
.build/render-previews -appLanguage en -AppleLanguages '(en)'
```
