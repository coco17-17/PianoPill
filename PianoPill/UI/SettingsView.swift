import SwiftUI

@MainActor
struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var diagnostics: Diagnostics
    @ObservedObject var sources: InputSources
    @ObservedObject var loginItem: LoginItem
    var onReset: () -> Void
    var onLanguage: () -> Void
    var onAccess: (AccessKind) -> Void
    @State private var language = L10n.language
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("PianoPill").font(.title2.weight(.semibold))
                    Text(sources.current?.name ?? L10n.text("系统输入法", "System Input"))
                        .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if diagnostics.canPost {
                    Label(L10n.text("允许键盘输入", "Keyboard access granted"), systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                } else {
                    Button(L10n.text("键盘授权向导", "Keyboard Access Guide")) { onAccess(.keyboard) }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal, 21).padding(.vertical, 12)
            Picker("", selection: $tab) {
                Text(L10n.text("常规", "General")).tag(0)
                Text(L10n.text("输入法", "Input Sources")).tag(1)
                Text(L10n.text("语音", "Voice")).tag(2)
                Text(L10n.text("权限", "Access")).tag(3)
            }.labelsHidden().pickerStyle(.segmented).padding(.horizontal, 22).padding(.bottom, 10)
            Divider()
            Form {
                switch tab {
                case 0: general
                case 1: inputSources
                case 2: voice
                default: access
                }
            }.formStyle(.grouped)
        }
        .frame(width: 542, height: 472)
    }

    private var languageChoice: Binding<L10n.Language> {
        Binding(get: { language }, set: { value in
            L10n.language = value
            language = value
            onLanguage()
        })
    }

    @ViewBuilder private var general: some View {
        Section {
            Toggle(L10n.text("登录后自动启动", "Open at login"),
                   isOn: Binding(get: { loginItem.registered }, set: { loginItem.setEnabled($0) }))
            if loginItem.status == .requiresApproval {
                Button(L10n.text("等待批准, 打开系统登录项", "Approval needed. Open Login Items"),
                       action: loginItem.openLoginSettings)
            }
            if loginItem.status == .notFound || loginItem.failure != nil {
                Text(loginItem.failure ?? L10n.text("找不到登录项. 请从应用程序目录打开 PianoPill.",
                                                     "Login item unavailable. Open PianoPill from Applications."))
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                Button(L10n.text("打开系统登录项", "Open Login Items"), action: loginItem.openLoginSettings)
            }
            LabeledContent(L10n.text("登录窗口键盘", "Login window keyboard")) {
                Button(L10n.text("打开锁屏设置", "Open Lock Screen Settings"), action: loginItem.openLockSettings)
            }
            Text(L10n.text("登录前由系统处理密码输入. 在锁屏 > 无障碍选项中打开无障碍键盘, 登录后可使用 PianoPill.",
                           "macOS handles passwords before login. In Lock Screen > Accessibility Options, enable Accessibility Keyboard. PianoPill starts after login."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        Section {
            Picker(L10n.text("界面语言", "Interface language"), selection: languageChoice) {
                ForEach(L10n.Language.allCases) { item in Text(item.title).tag(item) }
            }
            Picker(L10n.text("侧边条尺寸", "Handle size"), selection: $preferences.size) {
                ForEach(HandleSize.allCases, id: \.self) { size in Text(size.title).tag(size) }
            }.pickerStyle(.segmented)
            LabeledContent(L10n.text("侧边条位置", "Handle position")) {
                Button(L10n.text("恢复默认位置", "Reset Position"), action: onReset)
            }
            Toggle(L10n.text("点入文本框时自动显示键盘", "Show keyboard in text fields"), isOn: $preferences.autoKeyboard)
            if preferences.autoKeyboard && !diagnostics.axTrusted {
                Button(L10n.text("设置自动弹出权限", "Set Up Automatic Keyboard Access")) { onAccess(.focus) }
            }
            Toggle(L10n.text("分体键盘", "Split keyboard"), isOn: $preferences.split)
        }
        Section(L10n.text("操作方法", "Controls")) {
            Label(L10n.text("轻点或轻滑侧边条打开快捷菜单. 选择键盘后, 可点顶栏的麦克风进行语音输入.",
                            "Tap or lightly swipe the handle for shortcuts. Open the keyboard and tap the mic for voice input."),
                  systemImage: "keyboard")
            Label(L10n.text("长按侧边条再拖动, 松手时会贴到最近的左侧或右侧边缘.",
                            "Hold to reposition the handle. Release to dock at the nearest left or right edge."),
                  systemImage: "hand.draw")
            Label(L10n.text("按住空格滑动可移动光标. Shift、Control、Option 和 Command 可组合, 作用于下一个键.",
                            "Slide on Space to move the caret. Combine Shift, Control, Option and Command for the next key."),
                  systemImage: "arrow.left.and.right")
        }.font(.callout)
    }

    @ViewBuilder private var inputSources: some View {
        Section(L10n.text("屏幕键盘", "On-screen keyboard")) {
            inputChoice(.chinese, title: L10n.text("中文输入法", "Chinese input source"))
            inputChoice(.english, title: L10n.text("英文输入法", "English input source"))
            Button(L10n.text("刷新输入源", "Refresh Input Sources")) { sources.refresh() }
        }
        Section {
            Text(L10n.text("首次展开键盘默认使用简体拼音. 点语音旁的中或 EN 切换语言. 可在上方指定系统已启用的输入法.",
                           "The keyboard starts in Pinyin - Simplified. Tap the language key beside Voice to switch. To override the defaults, select an enabled input source above."))
            Text(L10n.text("中文拼音由系统组词. 点数字选候选, 空格确认, 减号和等号翻页. 若缺少输入法, 在系统设置 > 键盘 > 文字输入 > 编辑中添加.",
                           "Type Pinyin, then choose a candidate by number or press Space to confirm. Use minus and equals to page. Add missing sources in System Settings > Keyboard > Text Input > Edit."))
        }.font(.callout)
    }

    private func inputChoice(_ language: InputLanguage, title: String) -> some View {
        let selected = sources.preferredID(for: language)
        let choices = sources.options(for: language)
        let binding = Binding(get: { sources.preferredID(for: language) },
                              set: { sources.setPreferredID($0, for: language) })
        return Picker(title, selection: binding) {
            Text(L10n.text("自动选择", "Automatic")).tag("")
            ForEach(choices) { source in Text(source.name).tag(source.id) }
            if !selected.isEmpty && !choices.contains(where: { $0.id == selected }) {
                Text(L10n.text("已停用, 请重新选择", "Unavailable, choose another")).tag(selected)
            }
        }
    }

    @ViewBuilder private var voice: some View {
        Section {
            Picker(L10n.text("麦克风键", "Mic button"), selection: $preferences.voiceMode) {
                ForEach(VoiceMode.allCases, id: \.self) { mode in Text(mode.title).tag(mode) }
            }
            if preferences.voiceMode == .dictation {
                Text(L10n.text("先在系统设置 > 键盘中启用听写. 点入文本框再点麦克风. 琥珀色表示等待确认, 绿色声波表示编辑菜单已切换到停止听写. 再点一次可停止.",
                               "Enable Dictation in System Settings > Keyboard. Focus a text field and tap the mic. Amber means waiting. Green waves appear when Edit shows Stop Dictation. Tap again to stop."))
                if !diagnostics.axTrusted {
                    Button(L10n.text("听写授权向导", "Dictation Access Guide")) { onAccess(.dictation) }
                }
            } else {
                Picker(L10n.text("按键", "Key"), selection: voiceKey) {
                    ForEach(VoiceBinding.keys) { key in Text(key.title).tag(key.id) }
                }
                if !preferences.voiceBinding.isStandalone {
                    HStack {
                        ForEach(VoiceBinding.modifiers, id: \.name) { item in
                            Toggle(item.name, isOn: modifier(item.flag)).toggleStyle(.button)
                        }
                    }
                }
                if !preferences.voiceBinding.isValid {
                    Text(L10n.text("请选择至少一个修饰键.", "Choose at least one modifier.")).foregroundStyle(.orange)
                }
                Text(preferences.voiceMode == .hold
                     ? L10n.text("按住麦克风说话, 松手结束. 切换应用时立即释放, 单次最长 60 秒.",
                                 "Hold the mic to speak. Release to finish. Switching apps or reaching 60 seconds releases the shortcut.")
                     : L10n.text("每次轻点麦克风发送一次组合键.", "Each tap sends the shortcut once."))
            }
        }
        Section {
            Text(L10n.text("若应用没有听写菜单, 可改用与系统或输入法设置一致的语音快捷键. PianoPill 不录音, 听写语言和识别由系统或输入法管理.",
                           "If the app has no Dictation menu, set the same shortcut as macOS or your input method. That service handles audio and recognition. PianoPill does not record audio."))
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var voiceKey: Binding<CGKeyCode> {
        Binding(get: { preferences.voiceBinding.keyCode }, set: { code in
            var binding = preferences.voiceBinding
            binding.keyCode = code
            if binding.isStandalone { binding.flags = [] }
            preferences.voiceBinding = binding
        })
    }

    private func modifier(_ flag: CGEventFlags) -> Binding<Bool> {
        Binding(get: { preferences.voiceBinding.flags.contains(flag) }, set: { enabled in
            if enabled { preferences.voiceBinding.flags.insert(flag) }
            else { preferences.voiceBinding.flags.remove(flag) }
        })
    }

    @ViewBuilder private var access: some View {
        Section(L10n.text("输入权限", "Input access")) {
            accessRow(.keyboard)
            accessRow(.dictation)
            if Permissions.supportsAppSelection, let app = diagnostics.target {
                Text(L10n.text("正在检查 \(app.name) 的菜单权限. 切换 App 后请重新打开设置.",
                               "Checking menu access for \(app.name). Reopen settings after switching apps."))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button(L10n.text("打开系统设置", "Open System Settings")) {
                    if !Permissions.openPrivacy() { onAccess(.keyboard) }
                }
                Button(L10n.text("定位当前应用", "Show in Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
                Button(L10n.text("重新检查", "Check Again")) { diagnostics.checkPermissions() }
            }
        }
        Section(L10n.text("常见问题", "Troubleshooting")) {
            Text(L10n.text("在系统设置 > 隐私与安全性 > \(Permissions.controlPane) 中, 点 + 添加当前的 PianoPill.app 并打开开关.",
                           "Go to System Settings > Privacy & Security > \(Permissions.controlPane). Click + to add this copy of PianoPill.app and turn it on."))
            Text(L10n.text("听写菜单和键盘输入分别检查. 使用输入法语音快捷键只需发送按键. PianoPill 不录音, 不监听全局按键.",
                           "Dictation and key presses are checked separately. Voice shortcuts only need keyboard access. PianoPill does not record audio or monitor global keys."))
        }.font(.callout)
    }

    private func accessRow(_ kind: AccessKind) -> some View {
        let ready = diagnostics.granted(kind)
        let missing = diagnostics.needsTarget(kind)
        let label = kind == .dictation ? L10n.text("自动弹出与系统听写", "Auto-show and Dictation") : kind.title
        return LabeledContent(label) {
            if ready {
                Label(L10n.text("已授权", "Granted"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Text(missing ? L10n.text("需选择目标 App", "Focus an app") : L10n.text("未授权", "Not granted"))
                    .foregroundStyle(.secondary)
                Button(L10n.text("授权向导", "Setup Guide")) { onAccess(kind) }
            }
        }
    }
}
