import SwiftUI

@MainActor
struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var diagnostics: Diagnostics
    @ObservedObject var sources: InputSources
    var onReset: () -> Void
    var onLanguage: () -> Void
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
                    Button(L10n.text("开启键盘权限", "Enable Keyboard Access")) { tab = 3 }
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
            diagnostics.instruction = nil
            onLanguage()
        })
    }

    @ViewBuilder private var general: some View {
        Section {
            Picker(L10n.text("界面语言", "Interface language"), selection: languageChoice) {
                ForEach(L10n.Language.allCases) { item in Text(item.title).tag(item) }
            }
            Picker(L10n.text("悬浮球尺寸", "Ball size"), selection: $preferences.size) {
                ForEach(PillSize.allCases, id: \.self) { size in Text(size.title).tag(size) }
            }.pickerStyle(.segmented)
            LabeledContent(L10n.text("悬浮球位置", "Position")) {
                Button(L10n.text("恢复默认位置", "Reset Position"), action: onReset)
            }
            Toggle(L10n.text("分体键盘", "Split keyboard"), isOn: $preferences.split)
        }
        Section(L10n.text("操作方法", "Controls")) {
            Label(L10n.text("轻点悬浮球显示快捷键, 选择打开键盘. 点键盘顶栏的麦克风进行语音输入.",
                            "Tap the ball for shortcuts, choose Open Keyboard, then tap the mic for voice input."),
                  systemImage: "keyboard")
            Label(L10n.text("长按悬浮球半秒后拖动, 松手保存位置. 再次轻点可收起快捷键.",
                            "Hold the ball for half a second and drag. Release to save its position. Tap again to hide shortcuts."),
                  systemImage: "hand.draw")
            Label(L10n.text("按住空格后滑动可移动光标. 点一次 Shift 或 Command 作用于下一个键.",
                            "Hold Space and slide to move the caret. Shift and Command apply to the next key."),
                  systemImage: "arrow.left.and.right")
        }.font(.callout)
    }

    @ViewBuilder private var inputSources: some View {
        Section(L10n.text("屏幕键盘", "On-screen keyboard")) {
            inputChoice(.chinese, title: L10n.text("中文键", "Chinese key"))
            inputChoice(.english, title: L10n.text("英文键", "English key"))
            Button(L10n.text("刷新输入源", "Refresh Input Sources")) { sources.refresh() }
        }
        Section {
            Text(L10n.text("只有点键盘上的中或 EN 才会切换输入法. 自动选择优先沿用当前匹配的输入法, 其次选简体拼音或 ABC.",
                           "Tap the Chinese or EN key to switch. Automatic keeps a matching source or prefers Pinyin - Simplified and ABC."))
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
                Text(L10n.text("点入目标文本框, 再点麦克风. PianoPill 会使用前台应用的编辑菜单来操作系统听写. 请先在系统设置 > 键盘中启用听写.",
                               "Focus a text field, then tap the mic. PianoPill uses Dictation in the active app's Edit menu. Turn on Dictation in System Settings > Keyboard first."))
                if !diagnostics.axTrusted {
                    Button(L10n.text("检查辅助功能权限", "Check Accessibility Access")) { tab = 3 }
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
        Section {
            LabeledContent(L10n.text("发送键盘事件", "Post keyboard events")) {
                state(diagnostics.canPost)
                if !diagnostics.canPost {
                    Button(L10n.text("请求授权", "Request Access")) {
                        Permissions.requestPostAccess()
                        diagnostics.checkPermissions()
                    }
                }
            }
            LabeledContent(L10n.text("操作听写菜单 (AX)", "Use the Dictation menu (AX)")) {
                state(diagnostics.axTrusted)
                if !diagnostics.axTrusted {
                    Button(L10n.text("请求授权", "Request Access")) {
                        Permissions.requestMenuAccess()
                        diagnostics.checkPermissions()
                    }
                }
            }
            HStack {
                Button(L10n.text("打开系统设置", "Open System Settings"), action: openPrivacy)
                Button(L10n.text("定位当前应用", "Show in Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
                Button(L10n.text("重新检查", "Check Again")) { diagnostics.checkPermissions() }
            }
        }
        Section {
            Text(diagnostics.instruction ?? L10n.text(
                "在系统设置 > 隐私与安全性 > \(Permissions.controlPane)中检查 PianoPill. 若名称不同, 搜索辅助功能或设备控制. 确认授权的是当前应用, 然后点重新检查. 更新后可能需要重新授权.",
                "Check PianoPill under System Settings > Privacy & Security > \(Permissions.controlPane). If the name differs, search for Accessibility or Device Control. Verify the current copy, then click Check Again. Updates may require new permission."
            ))
            Text(L10n.text("仅在操作悬浮球或键盘时向前台应用发送按键. 不记录输入内容, 不读取剪贴板, 不监听全局键盘.",
                           "Only your interactions send keys to the active app. PianoPill does not log typing, read the clipboard or monitor the global keyboard."))
        }.font(.callout)
    }

    private func state(_ granted: Bool) -> some View {
        Label(granted ? L10n.text("已授权", "Granted") : L10n.text("未授权", "Not granted"),
              systemImage: granted ? "checkmark.circle.fill" : "lock.circle")
            .foregroundStyle(granted ? Color.green : Color.secondary)
    }

    private func openPrivacy() {
        let path = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        guard let url = URL(string: path), NSWorkspace.shared.open(url) else {
            diagnostics.instruction = L10n.text(
                "请手动打开隐私与安全性 > \(Permissions.controlPane), 确认 PianoPill 的权限后重新检查.",
                "Open Privacy & Security > \(Permissions.controlPane) manually, review PianoPill access and check again."
            )
            return
        }
    }
}
