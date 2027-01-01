import SwiftUI

@MainActor
struct AccessGuide: View {
    @ObservedObject var diagnostics: Diagnostics
    let kind: AccessKind
    let onClose: () -> Void
    let onNext: (AccessKind) -> Void
    let onRestart: @MainActor () async -> Bool
    @State private var showManual = false
    @State private var request = 0
    @State private var checked = false
    @State private var failedToOpen = false
    @State private var confirmRestart = false
    @State private var restarting = false
    @State private var restartFailed = false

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
            return L10n.text("屏幕键盘, 编辑键和语音快捷键需要向前台 App 发送按键. 无需开启输入监控.",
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
                step(3, checked && !ready ? L10n.text("尚未确认权限", "Access not confirmed")
                                         : L10n.text("返回后自动检查", "Access is checked on return")) {
                    Text(L10n.text("若已打开开关但仍不生效, 请重启 PianoPill 后再试.",
                                   "If the switch is on but access still fails, restart PianoPill and try again."))
                }
            }
            if restartFailed {
                Text(L10n.text("无法确认重启成功, 当前应用仍在运行. 请在访达中核对副本后手动重开.",
                               "Restart could not be confirmed. PianoPill is still running. Check this copy in Finder and reopen it manually."))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                if !diagnostics.needsTarget(kind) {
                    Button(restarting ? L10n.text("正在重启...", "Restarting...")
                                      : L10n.text("重启 PianoPill...", "Restart PianoPill...")) {
                        confirmRestart = true
                    }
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
        .disabled(restarting)
        .alert(L10n.text("重启 PianoPill?", "Restart PianoPill?"), isPresented: $confirmRestart) {
            Button(L10n.text("取消", "Cancel"), role: .cancel) {}
            Button(L10n.text("重启", "Restart"), role: .destructive) {
                restarting = true
                restartFailed = false
                Task {
                    let success = await onRestart()
                    restartFailed = !success
                    restarting = false
                }
            }
        } message: {
            Text(L10n.text("重启会清空本次运行的剪贴板历史. 系统剪贴板内容不会改变.",
                           "Restarting clears this session's clipboard history. The system clipboard stays unchanged."))
        }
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
        let addCurrent = L10n.text("若有旧副本, 先点 - 移除. 如果列表中没有当前副本, 点 + 添加下方应用.",
                                   "Remove any old copy with -. If this copy is missing, add it with +.")
        if Permissions.supportsAppSelection {
            if kind != .keyboard, let target = diagnostics.target {
                return addCurrent + L10n.text(" 再点信息按钮选择 \(target.name).", " Click Info and select \(target.name).")
            }
            return addCurrent + L10n.text(" 仅授权某个 App 后, 发送按键仍可能不可用.",
                                         " Access to one app may not allow key presses.")
        }
        return addCurrent + L10n.text(" 打开 PianoPill 旁的开关.", " Turn on PianoPill.")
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
