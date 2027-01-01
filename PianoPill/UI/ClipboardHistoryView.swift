import SwiftUI

@MainActor
struct ClipboardHistoryView: View {
    static let size = CGSize(width: 358, height: 428)
    @ObservedObject var history: ClipboardHistory
    var onClose: () -> Void

    private enum CopyResult: Equatable { case copied(UUID), failed }

    @State private var copyResult: CopyResult?
    private var accent: Color { Color(nsColor: Ink.accentText) }
    private var soft: Color { Color(nsColor: Ink.soft) }
    private var warning: Color {
        Ink.isDark ? Color(red: 1, green: 0.77, blue: 0.56) : Color(red: 0.66, green: 0.24, blue: 0.04)
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "list.clipboard").foregroundStyle(accent)
                Text(L10n.text("剪贴板历史", "Clipboard History")).fontWeight(.semibold)
                Spacer(minLength: 0)
                if history.isEnabled {
                    Text("\(history.entries.count) / \(ClipboardHistory.maxItems)")
                        .font(.system(size: 13).monospacedDigit()).foregroundStyle(soft)
                }
                Button {
                    copyResult = nil
                    onClose()
                } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .semibold))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                        .background(Circle().fill(soft.opacity(0.09)).padding(4))
                }
                .accessibilityLabel(L10n.text("关闭面板", "Close Panel"))
            }
            .font(.system(size: 17))
            if history.isEnabled {
                records
            } else {
                introduction
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 14))
        .foregroundStyle(Color(nsColor: Ink.foreground))
        .padding(16)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(LinearGradient(colors: [Color(nsColor: Ink.surfaceTop), Color(nsColor: Ink.surfaceBottom)],
                                   startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 23))
        .overlay {
            ZStack {
                RoundedRectangle(cornerRadius: 23).strokeBorder(soft.opacity(0.22))
                RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(Ink.isDark ? 0.08 : 0.88)).padding(1)
            }
            .allowsHitTesting(false)
        }
        .environment(\.colorScheme, Ink.isDark ? .dark : .light)
    }

    private var introduction: some View {
        let count = ClipboardHistory.maxItems
        let bytes = ClipboardHistory.maxBytes.formatted()
        return VStack(alignment: .leading, spacing: 20) {
            Spacer(minLength: 0)
            detail("doc.on.clipboard", L10n.text(
                "开启时读取当前剪贴板, 系统可能请求粘贴权限. 关闭面板后仍会记录新复制的文本.",
                "Reads the current clipboard and new copies, even with the panel closed. macOS may ask for paste access."
            ))
            detail("memorychip", L10n.text(
                "只在内存中保留最近 \(count) 条普通文本, 每条最多 \(bytes) 字节. 停用或退出即清空.",
                "Keeps the last \(count) plain text items in memory, up to \(bytes) bytes each. Stopping or quitting clears the history."
            ))
            detail("lock.shield", L10n.text(
                "没有保密标记的密码等敏感文本也可能被记录.",
                "Passwords and other sensitive text may appear here if not marked as private."
            ))
            Spacer(minLength: 0)
            Button { history.start() } label: {
                Text(L10n.text("开启剪贴板历史", "Turn On Clipboard History"))
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color(nsColor: Ink.accent), in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private func detail(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(accent).frame(width: 24)
            Text(text).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6)
    }

    @ViewBuilder private var records: some View {
        if history.isBlocked {
            HStack(spacing: 10) {
                Text(L10n.text(
                    "读取已暂停. 请在系统设置中允许 PianoPill 从其他 App 粘贴, 再点重试.",
                    "Reading paused. Allow PianoPill to paste from other apps in System Settings, then retry."
                ))
                .foregroundStyle(warning).fixedSize(horizontal: false, vertical: true)
                Button { history.start() } label: {
                    Text(L10n.text("重试", "Retry")).fontWeight(.semibold).foregroundStyle(accent)
                        .frame(width: 72, height: 44)
                        .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .font(.system(size: 13))
        }
        if history.entries.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "doc.on.clipboard").font(.system(size: 30)).foregroundStyle(accent)
                Text(L10n.text("暂无历史记录", "No history yet")).fontWeight(.medium)
                if !history.isBlocked {
                    Text(L10n.text("新复制的普通文本会显示在这里.", "New plain text copies will appear here."))
                        .foregroundStyle(soft)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            feedback
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(history.entries, id: \.id) { entry in
                        row(entry)
                    }
                }
            }
        }
        HStack(spacing: 8) {
            Button {
                copyResult = nil
                history.clear()
            } label: {
                Label(L10n.text("清空历史", "Clear History"), systemImage: "trash")
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(soft.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
            }
            .disabled(history.entries.isEmpty)
            Button {
                copyResult = nil
                history.stop()
            } label: {
                Label(L10n.text("停用并清空", "Stop & Clear"), systemImage: "stop.circle")
                    .foregroundStyle(warning).frame(maxWidth: .infinity, minHeight: 46)
                    .background(warning.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
            }
        }
        .fontWeight(.medium)
    }

    private var feedback: some View {
        Group {
            switch copyResult {
            case .copied:
                Text(L10n.text("已复制到剪贴板", "Copied to clipboard")).foregroundStyle(accent)
            case .failed:
                Text(L10n.text("写入剪贴板失败, 点按条目重试.", "Can't write to clipboard. Tap an item to retry."))
                    .foregroundStyle(warning)
            case nil:
                Text(L10n.text("点按条目复制, 不会自动粘贴.", "Tap to copy. Paste manually."))
                    .foregroundStyle(soft)
            }
        }
        .font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading)
        .task(id: copyResult) {
            guard case .copied = copyResult else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copyResult = nil }
        }
    }

    private func row(_ entry: ClipboardHistory.Entry) -> some View {
        HStack(spacing: 0) {
            Button {
                copyResult = history.copy(entry) ? .copied(entry.id) : .failed
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: copyResult == .copied(entry.id) ? "checkmark.circle.fill" : "doc.on.doc")
                        .foregroundStyle(accent).frame(width: 18)
                    Text(verbatim: entry.text.trimmingCharacters(in: .whitespacesAndNewlines))
                        .lineLimit(2).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12).frame(height: 59).contentShape(Rectangle())
            }
            .accessibilityHint(L10n.text("复制到剪贴板", "Copy to clipboard"))
            Divider().frame(height: 26)
            Button {
                copyResult = nil
                history.remove(entry)
            } label: {
                Image(systemName: "trash").foregroundStyle(soft)
                    .frame(width: 48, height: 59).contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.text("删除这条记录", "Delete Item"))
        }
        .background(.white.opacity(Ink.isDark ? 0.07 : 0.72), in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(soft.opacity(0.15)).allowsHitTesting(false))
    }
}
