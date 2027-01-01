enum PillAction: String, Codable, CaseIterable {
    case selectAll, copy, paste, undo, redo, enter, backspace, lineEnd, keyboard, clipboard, theme

    var title: String {
        switch self {
        case .selectAll: L10n.text("全选", "Select All")
        case .copy: L10n.text("复制", "Copy")
        case .paste: L10n.text("粘贴", "Paste")
        case .undo: L10n.text("撤销", "Undo")
        case .redo: L10n.text("重做", "Redo")
        case .enter: L10n.text("回车", "Return")
        case .backspace: L10n.text("退格", "Delete")
        case .lineEnd: L10n.text("行尾", "Line End")
        case .keyboard: L10n.text("键盘", "Keyboard")
        case .clipboard: L10n.text("剪贴板历史", "Clipboard History")
        case .theme: L10n.text("切换主题", "Switch Theme")
        }
    }

    var symbol: String {
        switch self {
        case .selectAll: "selection.pin.in.out"
        case .copy: "doc.on.doc"
        case .paste: "doc.on.clipboard"
        case .undo: "arrow.uturn.backward"
        case .redo: "arrow.uturn.forward"
        case .enter: "return"
        case .backspace: "delete.left"
        case .lineEnd: "arrow.right.to.line"
        case .keyboard: "keyboard"
        case .clipboard: "list.clipboard"
        case .theme: "circle.lefthalf.filled"
        }
    }
}
