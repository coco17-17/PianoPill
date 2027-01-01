# 验证记录 / Verification

2027-01-01 · PianoPill 0.1.0 · arm64 · App `f470e81` · Tests `217385e`

## 已验证 / Verified

| 环境 / Environment | 检查 / Check | 结果 / Result |
| --- | --- | --- |
| 开发机 / Build Mac, macOS 27.3.1 (26C91), Xcode 27.3 | XCTest, Swift 严格并发检查 / strict concurrency checks | 60 项通过, 0 项跳过, 0 项失败 / 60 passed, 0 skipped, 0 failed |
| 开发机 / Build Mac | AppKit 面板与界面 / AppKit panels and views | 中英文界面离屏渲染完成. 全键盘和分体面板均不接管键盘焦点 / Rendered both languages offscreen. Neither keyboard layout can become the key window |
| 开发机 / Build Mac | Release, arm64, ad hoc, SHA-256 | 应用及 DMG 验签通过, 只读挂载后再次验证镜像内应用 / Verified the app and disk image, then verified the enclosed app on a read-only mount |
| Xiaomi Pad 8 Pro, macOS 27.3 (26C5035r), arm64 | 普通图形会话, 临时目录启动 / Temporary launch as the logged-in desktop user | 主程序 SHA-256 与开发机一致, 签名有效, 胶囊和一个完整键盘面板可见 / Matching executable checksum, valid signature, pill and one full keyboard panel visible |
| Pad | 输入源与听写状态 / Input sources and Dictation | 检测到简体拼音和 ABC, 系统听写已启用 / Simplified Pinyin and ABC found, system Dictation enabled |
| Pad | 简体中文与英文各一轮 / One run per interface language | 每轮 60 个用例, 5,980 次断言, 0 次失败 / 60 cases and 5,980 assertions per run, 0 failures |
| Pad, 开发机 / Pad and build Mac | 模拟面板交互 / Simulated panel interactions | 轮盘依次触发全选、复制、行尾、粘贴、撤销, 每次一对按键. 两个麦克风键交接和失焦时按键均配对释放 / Each edit produced one key pair. Voice keys were released on handoff and focus loss |

开发机使用 XCTest. Pad 使用在开发机编译的独立检查程序运行同一组用例, 不依赖 Pad 上的开发工具. 测试覆盖胶囊展开、两种布局、输入源选择、拼音键码和候选确认、编辑轮盘、长按释放、失焦取消和听写菜单匹配. 测试使用模拟输入源和接收器, 不向其他应用发送操作, 不录制用户输入或音频. README 中的图片由应用视图离屏渲染.

The build Mac ran XCTest. A standalone runner compiled on the build Mac executed the same cases on the Pad without development tools on the device. Coverage includes opening the keyboard, both layouts, input source selection, Pinyin key codes and candidate confirmation, the edit wheel, key release, focus loss and Dictation menu matching. Test doubles isolate input sources and event delivery. The tests neither send input to other apps nor capture user input or audio. The README images are offscreen renders of the app views.

## 仍需人工确认 / Manual checks pending

Pad 测试版启动时, 发送键盘事件和操作听写菜单两项权限均未授予. 完成[首次授权](../README.md#第一次使用)后, 在空白文档中按下表检查真实上屏和语音识别. 不需要提供个人文本或音频.

At launch on the Pad, keyboard posting and Dictation menu access were both ungranted. After [granting access](../README.md#first-use), use a blank document for the following checks. No personal text or audio is needed.

| 操作 / Action | 预期 / Expected |
| --- | --- |
| 点胶囊的键盘, 选择 EN, 输入 `piano` / Open Keyboard, tap EN and type `piano` | 文本框保持焦点且只出现一次 `piano` / Focus stays in the field and `piano` appears once |
| 滑动轮盘依次全选、复制、行尾、粘贴, 再撤销 / Use Select All, Copy, Line End, Paste, then Undo | 粘贴后为 `pianopiano`, 撤销后为 `piano` / Paste gives `pianopiano` and Undo restores `piano` |
| 点中, 输入 `nihao`, 选择"你好" / Tap 中, type `nihao` and choose 你好 | 系统候选列表可选, 确认后插入中文 / The system offers candidates and inserts the chosen Chinese text |
| 点语音, 说一句短语并结束 / Tap Voice, dictate a short phrase and stop | 查看前台应用的听写状态及转写结果 / Check the app's Dictation indicator and resulting text |
| 配置输入法的语音快捷键, 点按或按住后松开 / Configure an input method shortcut, then tap or hold and release | 触发一次语音输入, 松手或切换应用后无残留按键 / Voice triggers once and no keys remain held after release or an app switch |
| 旋转设备, 切换缩放或显示器, 进入全屏并睡眠唤醒 / Rotate the display, change scaling or displays, enter full screen and wake from sleep | 胶囊和键盘可见, 触控命中正确, 无多余输入 / Panels stay visible and touches reach the intended keys without extra input |
