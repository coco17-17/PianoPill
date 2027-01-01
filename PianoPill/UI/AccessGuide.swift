import SwiftUI

@MainActor
struct AccessGuide: View {
    @ObservedObject var diagnostics: Diagnostics
    let kind: AccessKind
    let onClose: () -> Void
    let onNext: (AccessKind) -> Void
    @State private var showManual = false
    @State private var request = 0
    @State private var checked = false
    @State private var failedToOpen = false

    private var ready: Bool { diagnostics.granted(kind) }

    private var next: AccessKind? {
        if kind != .keyboard && !diagnostics.canPost { return .keyboard }
        if kind == .keyboard && !diagnostics.axTrusted && !diagnostics.needsTarget(.focus) { return .focus }
        return nil
    }

    private var explanation: String {
        if ready {
            return L10n.text("权限已确认. 请回到文本框重新操作, 之前的按键不会自动补发.",
                             "Access confirmed. Return to your text field and try again. Previous keys will not be resent.")
        }
        if diagnostics.needsTarget(kind) {
            return L10n.text("请先回到需要输入的 App, 点入文本框后再打开此向导.",
                             "Focus a text field in the app you want to use, then reopen this guide.")
        }
        switch kind {
        case .keyboard:
            return L10n.text("屏幕键盘、编辑键和语音快捷键需要向前台 App 发送按键. 无需开启输入监控.",
                             "Allow key presses for typing, editing and voice shortcuts. Input Monitoring is unnecessary.")
        case .dictation:
            return L10n.text("允许通过前台 App 的编辑菜单启动听写. 请在系统设置 > 键盘中开启听写.",
                             "Allow the active app’s Edit menu to start Dictation. Turn on Dictation in System Settings > Keyboard.")
        case .focus:
            return L10n.text("自动弹出键盘需要检查焦点控件的类型和可编辑状态. 不读取文本框内容.",
                             "Auto-show checks the focused control’s role and whether it is editable. It never reads field contents.")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: ready ? "checkmark.shield.fill" : "lock.shield")
                    .font(.system(size: 29, weight: .medium))
                    .foregroundStyle(ready ? Color.green : Color.accentColor)
                    .frame(width: 52, height: 52)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text(kind.title).font(.title2.weight(.semibold))
                    Text(explanation).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if ready {
                Button(showManual ? L10n.text("收起手动步骤", "Hide Manual Steps")
                                  : L10n.text("仍不可用? 查看手动步骤", "Still not working? Show manual steps")) {
                    showManual.toggle()
                }
            }
            if (!ready || showManual) && !diagnostics.needsTarget(kind) {
                Divider()
                step(1, L10n.text("向系统请求权限", "Ask macOS for access")) {
                    Text(request == 0
                         ? L10n.text("仅在你点按按钮后请求. 没有弹窗时请继续第 2 步.",
                                     "Only requested when you click. If no dialog appears, continue to step 2.")
                         : L10n.text("已发出请求. 如未出现系统提示, 可以手动添加.",
                                     "Request sent. If there is no system prompt, add the app manually."))
                    Button(request == 0 ? L10n.text("请求授权", "Request Access") : L10n.text("再次请求", "Request Again")) {
                        checked = false
                        request += 1
                        Permissions.request(kind, for: diagnostics.target)
                    }.buttonStyle(.borderedProminent).disabled(ready)
                }
                step(2, L10n.text("在隐私与安全性中找到 PianoPill", "Find PianoPill in Privacy & Security")) {
                    Text(L10n.text("系统设置 > 隐私与安全性 > \(Permissions.controlPane)",
                                   "System Settings > Privacy & Security > \(Permissions.controlPane)"))
                        .fontWeight(.medium)
                    Text(manualStep)
                    HStack {
                        Button(L10n.text("打开系统设置", "Open System Settings")) {
                            failedToOpen = !Permissions.openPrivacy()
                        }
                        Button(L10n.text("定位当前应用", "Show in Finder")) {
                            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                        }
                    }
                    Text(Bundle.main.bundleURL.path).font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled).lineLimit(2).truncationMode(.middle).foregroundStyle(.secondary)
                    if failedToOpen {
                        Text(L10n.text("无法跳转, 请按上方路径手动打开.", "Follow the path above to open settings manually."))
                            .foregroundStyle(.orange)
                    }
                }
                step(3, L10n.text("回到这里确认", "Return to verify")) {
                    Text(checked
                         ? L10n.text("仍未确认. 若有旧版记录, 核对路径后移除旧项, 重新添加当前副本. 按系统提示退出并重开.",
                                     "Still unconfirmed. Check the path, replace any outdated entry with this copy and reopen if macOS asks.")
                         : L10n.text("返回时会自动检查. 更新后可能需要重新添加当前副本.",
                                     "Access is checked on return. An update may require adding the new copy."))
                }
            }
            Divider()
            HStack {
                if !ready && !diagnostics.needsTarget(kind) {
                    Label(checked ? L10n.text("尚未确认", "Unconfirmed") : L10n.text("等待授权", "Waiting for access"),
                          systemImage: "lock").foregroundStyle(.secondary)
                }
                Spacer()
                Button(ready ? L10n.text("完成", "Done") : L10n.text("稍后", "Later"), action: onClose)
                    .keyboardShortcut(.cancelAction)
                if ready, let next {
                    Button(L10n.text("检查", "Check ") + next.title) { onNext(next) }
                        .keyboardShortcut(.defaultAction)
                } else if !diagnostics.needsTarget(kind) {
                    Button(L10n.text("重新检查", "Check Again")) {
                        diagnostics.checkPermissions()
                        checked = true
                    }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .controlSize(.large)
        .padding(22).frame(width: 508, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .task(id: request) {
            guard request > 0 else { return }
            for _ in 0..<60 {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                diagnostics.checkPermissions()
                if ready { return }
            }
            checked = true
        }
    }

    private var manualStep: String {
        if Permissions.supportsAppSelection {
            if kind != .keyboard, let target = diagnostics.target {
                return L10n.text("点 + 添加当前副本, 再点信息按钮, 只选择要使用的 App, 如 \(target.name).",
                                 "Use + to add this copy. Click Info and choose the apps you need, such as \(target.name).")
            }
            return L10n.text("点 + 选择当前副本, 核对系统提示. 仅授权某个 App 后, 发送按键仍可能不可用.",
                             "Use + to select this copy and review the system prompt. Access to one app may not allow key presses.")
        }
        return L10n.text("打开 PianoPill 旁的开关. 列表中没有时点 + 添加下方副本. 名称不同时可搜索设备控制或辅助功能.",
                         "Enable PianoPill. If missing, use + to add the copy below. You can also search for Device Control or Accessibility.")
    }

    private func step<Content: View>(_ number: Int, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(String(number)).font(.headline).foregroundStyle(Color.accentColor)
                .frame(width: 24, height: 24).background(Color.accentColor.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                content().font(.callout)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
