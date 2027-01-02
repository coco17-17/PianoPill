<p align="center">
  <img src="docs/images/pianopill.png" width="108" alt="PianoPill">
</p>

<h1 align="center">PianoPill</h1>

<p align="center">
  轻点屏幕边缘, 打开键盘和常用编辑工具.
</p>

<p align="center">
  <strong>0.1.2</strong> · macOS 14+ · arm64 · Swift · <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <strong><a href="https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg">下载 DMG</a></strong> ·
  <a href="https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg.sha256">SHA-256</a> ·
  <strong><a href="https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPillLockKeyboard-0.1.2-GUI-arm64.zip">锁屏键盘助手图形版 ZIP</a></strong> ·
  <a href="https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPillLockKeyboard-0.1.2-GUI-arm64.zip.sha256">SHA-256</a> ·
  <a href="https://github.com/coco17-17/PianoPill/releases/tag/v0.1.2">版本说明</a>
</p>

<p align="center">
  <strong>简体中文</strong> · <a href="README.en.md">English</a> ·
  <a href="#安装与首次输入">安装</a> · <a href="#编译">编译</a> ·
  <a href="docs/Verification.md">验证记录</a>
</p>

PianoPill 是为触屏操作设计的 macOS 原生屏幕键盘. 在文本框中点一下, 键盘就能自动弹出. 如果只需要复制或撤销, 轻点屏幕右侧的细条即可. 键盘和快捷菜单不会抢走输入焦点.

![浅色完整键盘, 顶栏显示简体拼音、中英文切换、语音、分体和收起按钮](docs/images/keyboard-zh.png)

## 安装与首次输入

<img align="right" src="docs/images/installer.png" width="84" alt="PianoPill 安装镜像">

1. 下载 [PianoPill v0.1.2 安装包](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg). 使用 [SHA-256 校验文件](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPill-0.1.2-arm64.dmg.sha256) [核对下载内容](docs/Verification.md#sha-256). 应用和镜像使用 ad hoc 签名, 未经 Apple 公证.
2. 打开 DMG, 把 `PianoPill.app` 拖入 `Applications`. 弹出镜像, 从应用程序目录启动. 首次启动时在屏幕右侧中间找到侧边条.
3. 在"文本编辑"中点入空白文稿, 轻点侧边条, 选择 **打开键盘**. 如需授权, 按[权限设置](#权限与登录)操作, 再回到文稿.
4. 首次打开键盘时默认优先选择简体拼音. 输入 `nihao`, 在输入法候选中选择"你好". 点 **语音** 旁的 **中** 切换到英文, 输入 `piano`. 点 **EN** 切回中文.

## 侧边条与剪贴板

<p align="center">
  <img src="docs/images/shortcuts-zh.png" width="350" alt="右侧边条和快捷菜单, 底部可切换深色">
  &nbsp;&nbsp;
  <img src="docs/images/clipboard-zh.png" width="273" alt="剪贴板历史, 显示四条示例文本">
</p>

| 想做什么 | 操作 |
| --- | --- |
| 打开或收起菜单 | 轻点或轻滑侧边条. 菜单可以打开键盘和剪贴板, 也可以直接全选、复制、粘贴、移到行尾、撤销、重做、回车或退格. |
| 移动侧边条 | 长按约半秒再拖动. 松手后贴到最近的左边或右边, 并记住高度. 找不到时, 点菜单栏的键盘图标, 选择 **复位位置**. |
| 切换外观 | 点菜单底部的 **切换到深色** 或 **切换到浅色**. 默认浅色, 深色侧边条中间有一个浅色圆点. 重启后保留选择. |
| 复用复制过的文字 | 在 **剪贴板历史** 中选择 **开启剪贴板历史**. 点一条记录将它复制回系统剪贴板, 再点 **粘贴** 插入. |

剪贴板历史默认关闭. 开启时读取当前文本, 关闭面板后继续记录. 最多在内存中保留 30 条去重的普通文本, 单条上限为 10,000 个 UTF-8 字节. 快速连续复制可能漏掉中间项. 若读取暂停, 检查粘贴权限后点 **重试**.

**停用并清空** 或退出会清除历史, 系统剪贴板保持不变. 应用会跳过带有常见保密、临时或自动生成标记的内容. 未标记的敏感文字仍可能被记录, 复制前可从菜单栏停用历史.

## 键盘与语音

![深色分体键盘, 左半边切换语言或启动语音, 右半边合并或收起键盘](docs/images/split-zh.png)

- 点顶栏的 **分体** 或 **合并** 切换布局. 拖动顶栏空白处移动键盘, 分体时两边一起移动. 按住空格左右滑动可移动光标, 长按退格可连续删除.
- 点 Shift、Control、Option 或 Command 后再点目标键. 可以组合多个修饰键, 也可以再点一次取消. 例如在英文键盘依次点 `Shift`, `a`, `a`, 会输入 `Aa`.
- 在 **设置与权限 > 输入法** 指定中英文输入源. 如果缺少简体拼音或 ABC, 在 **系统设置 > 键盘 > 文字输入 > 编辑** 中添加. 界面语言和输入法分开设置.

<img src="docs/images/voice-zh.gif" width="443" alt="语音键从待机进入琥珀色等待状态, 确认听写后显示蓝色声波和停止按钮">

在 **系统设置 > 键盘** 启用听写, 点入文本框后点 **语音**. 琥珀色表示等待确认. 按钮变蓝并出现声波后开始说话, 再点一次停止. 前台 App 没有听写菜单时, 可在 **设置与权限 > 语音** 中选 **点按快捷键** 或 **按住说话**, 配置与系统或输入法一致的快捷键. 按住说话最长 60 秒, 松手或切换 App 时释放. 音频和识别由系统或输入法处理, PianoPill 不录音.

## 权限与登录

<p align="center">
  <img src="docs/images/settings-zh.png" width="542" alt="设置与权限的常规页, 包含登录启动、锁屏设置、界面语言和侧边条尺寸">
</p>

点菜单栏的键盘图标, 打开 **设置与权限 > 权限**. **键盘输入** 用于发送按键、编辑命令和语音快捷键. **自动弹出与系统听写** 需要访问目标 App. 两项分别检查.

1. 在授权向导中点 **打开系统设置**, 按提示进入 **隐私与安全性** 下的对应项目. 没有选中目标 App 时也可以先添加 PianoPill.
2. 点 **定位当前应用** 核对运行路径. 如果列表中没有该副本, 用 `+` 添加并打开开关. 要检查某个 App 的权限, 先点入该 App 的文本框再打开向导. 支持按 App 授权时, 为自动弹出和听写选择目标 App.
3. 返回后会自动检查, 也可以点 **重新检查**. 回到文本框重新输入, 之前受阻的按键不会补发.

**更新后开关已打开, 仍无法输入**. 先重启 PianoPill. 如果授权向导仍提示缺少权限, 点 **定位当前应用**. 在向导指定的系统权限列表中, 选中旧的 PianoPill 条目, 点 `-` 移除, 再用 `+` 添加刚才定位到的 `PianoPill.app`, 打开开关并重新检查.

在 **常规** 中可调节侧边条尺寸, 选择界面语言, 或关闭自动弹出. 访达搜索、系统设置搜索和聚焦也可以自动弹出键盘. 应用只检查控件类型、保护标记和可编辑状态, 不读取文本. 识别到密码框或只读控件时不触发. 离开文本框会收起自动打开的键盘, 手动打开的键盘需自行收起.

从系统或用户的应用程序目录首次启动时, PianoPill 会尝试注册 **登录后自动启动**. 可在 **常规** 中关闭或查看待批准状态. 输入登录密码时由 macOS 提供键盘. 点 **打开锁屏设置**, 在 **无障碍选项** 中启用 [无障碍键盘](https://support.apple.com/zh-cn/guide/mac-help/mchlaa57f797/27/mac/27).

若需要在登录后锁屏时自动显示系统键盘, 下载 [锁屏键盘助手图形版 ZIP](https://github.com/coco17-17/PianoPill/releases/download/v0.1.2/PianoPillLockKeyboard-0.1.2-GUI-arm64.zip). 在访达中解压, 双击 **PianoPill Lock Keyboard.app** 并点 **安装**. 卸载时再次双击同一应用, 点 **卸载**. 全程无需终端, 可以保留桌面版及其原有权限.

在 **系统设置 > 无障碍 > 键盘 > 无障碍键盘** 的详情中关闭 **闲置一段时间后淡化面板**, 可防止键盘在等待输入时隐藏. 详见[助手安装与卸载说明](LockScreen/README.md).

## 编译

在 Apple Silicon Mac 上使用 Xcode 26 或更高版本. 打开 `PianoPill.xcodeproj` 选择共享方案, 或在仓库根目录运行以下命令.

```sh
xcodebuild test -project PianoPill.xcodeproj -scheme PianoPill \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$PWD/.build/DerivedData" -parallel-testing-enabled NO \
  CODE_SIGN_IDENTITY=- ARCHS=arm64
./scripts/package.sh
```

`dist/` 包含应用、DMG、独立的锁屏键盘助手 ZIP 和两个安装包各自的 SHA-256 校验文件. [GitHub Actions](.github/workflows/ci.yml) 在拉取请求和推送到 `main` 时测试并上传安装包. 推送与版本号匹配的 `vX.Y.Z` 标签才会发布 GitHub Release.

[图标与截图生成](docs/Verification.md#previews) · [MIT 许可证](LICENSE)
