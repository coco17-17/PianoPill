# 验证记录 / Verification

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

测试使用模拟输入源、事件接收器、剪贴板和登录项服务. 之前的 [Xiaomi Pad 8 Pro 验证记录](https://github.com/coco17-17/PianoPill/blob/12f10457a57ce3be73e23bad7c66df6399fdf41d/docs/Verification.md) 对应旧版界面, 两种语言各通过 60 项检查. 下表列出当前版本的实机复核步骤.

Tests use simulated input sources, event sinks, clipboard and login services. The [earlier Xiaomi Pad 8 Pro report](https://github.com/coco17-17/PianoPill/blob/12f10457a57ce3be73e23bad7c66df6399fdf41d/docs/Verification.md) covers a previous interface with 60 checks in each language. Use the checklist below for the current build.

## 实机复核 / Device checklist

先按[权限与登录](../README.md#权限与登录)完成设置, 在空白文稿中测试. Follow [Access and login](../README.md#access-and-login) and use a blank document.

| 操作 / Action | 预期 / Expected |
| --- | --- |
| 轻点侧边条, 再长按拖到另一边 / Tap the handle, then hold and drag to the other side | 轻点开关菜单, 拖动只改变位置. / A tap toggles the menu. A drag changes position without triggering a shortcut. |
| 选择深色, 切换分体布局, 重新启动 / Switch to dark mode and split layout, then relaunch | 主题、贴边位置和布局保留. / Theme, docked position and layout persist. |
| 依次点入文稿、访达搜索、系统设置搜索、聚焦和密码框 / Focus a document, Finder search, System Settings search, Spotlight and a password field | 自动弹出的键盘跟随支持的编辑框, 跳过密码框. / Auto-show follows supported editable controls and skips secure fields. |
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
