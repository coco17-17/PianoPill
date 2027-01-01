import Carbon.HIToolbox
import Combine
import Foundation

enum InputLanguage: String, CaseIterable {
    case chinese, english

    fileprivate var standardID: String {
        switch self {
        case .chinese: "com.apple.inputmethod.SCIM.ITABC"
        case .english: "com.apple.keylayout.ABC"
        }
    }
}

struct KeyboardSource: Identifiable, Equatable {
    let id: String
    let name: String
    let language: InputLanguage?
    let isSimplifiedChinese: Bool

    init(id: String, name: String, languages: [String]) {
        self.id = id
        self.name = name.isEmpty ? id : name
        // TIS 的首个语言码标识该输入源的主要用途. 其余语言可能只共享键位.
        let primary = languages.first.map { Locale.Language(identifier: $0) }
        isSimplifiedChinese = id == InputLanguage.chinese.standardID ||
            (primary?.languageCode?.identifier == "zh" && primary?.script?.identifier == "Hans")
        switch primary?.languageCode?.identifier {
        case "zh", "cmn", "yue": language = .chinese
        case "en": language = .english
        default: language = InputLanguage.allCases.first { $0.standardID == id }
        }
    }
}

@MainActor
protocol KeyboardSourceProvider: AnyObject {
    var current: KeyboardSource? { get }
    var available: [KeyboardSource] { get }
    var onChange: (() -> Void)? { get set }
    func select(id: String) -> OSStatus
}

@MainActor
final class InputSources: ObservableObject {
    private let provider: KeyboardSourceProvider
    private let defaults: UserDefaults
    private static let preferenceKey = "preferredKeyboardSources"
    @Published private var preferred: [String: String]
    @Published private(set) var current: KeyboardSource?
    @Published private(set) var available: [KeyboardSource] = []
    var onChange: (() -> Void)?

    convenience init() {
        self.init(provider: SystemKeyboardSources(), defaults: .standard)
    }

    init(provider: KeyboardSourceProvider, defaults: UserDefaults) {
        self.provider = provider
        self.defaults = defaults
        preferred = defaults.dictionary(forKey: Self.preferenceKey) as? [String: String] ?? [:]
        provider.onChange = { [weak self] in self?.refresh() }
        refresh()
    }

    func refresh() {
        let sources = provider.available
        let selected = provider.current
        guard available != sources || current != selected else { return }
        if available != sources { available = sources }
        if current != selected { current = selected }
        onChange?()
    }

    func options(for language: InputLanguage) -> [KeyboardSource] {
        available.filter { $0.language == language }
    }

    func preferredID(for language: InputLanguage) -> String {
        preferred[language.rawValue] ?? ""
    }

    func setPreferredID(_ id: String, for language: InputLanguage) {
        guard id != preferredID(for: language),
              id.isEmpty || options(for: language).contains(where: { $0.id == id }) else { return }
        preferred[language.rawValue] = id.isEmpty ? nil : id
        defaults.set(preferred, forKey: Self.preferenceKey)
        onChange?()
    }

    func toggleLanguage() -> String? {
        refresh()
        return select(current?.language == .chinese ? .english : .chinese)
    }

    func select(_ language: InputLanguage) -> String? {
        refresh()
        let choices = options(for: language)
        guard let first = choices.first else {
            let name = language == .chinese ? L10n.text("简体拼音", "Pinyin - Simplified") : "ABC"
            return L10n.text("请在系统设置 > 键盘 > 文字输入 > 编辑中添加\"\(name)\".",
                             "Add \(name) in System Settings > Keyboard > Text Input > Edit.")
        }
        let id = preferredID(for: language)
        let target: KeyboardSource
        if id.isEmpty {
            let currentChoice = choices.first { $0.id == current?.id }
            let standard = choices.first { $0.id == language.standardID }
            if language == .chinese {
                target = standard ?? choices.first(where: \.isSimplifiedChinese) ?? currentChoice ?? first
            } else {
                target = currentChoice ?? standard ?? first
            }
        } else if let preferred = choices.first(where: { $0.id == id }) {
            target = preferred
        } else {
            return L10n.text("首选输入法不可用. 请在 PianoPill 设置中重新选择.",
                             "Preferred input source unavailable. Choose another in PianoPill Settings.")
        }
        guard current?.id != target.id else { return nil }
        let status = provider.select(id: target.id)
        refresh()
        guard status == noErr, current?.id == target.id else {
            return L10n.text("未能切换到 \(target.name). 请从菜单栏的输入法菜单中选择.",
                             "Couldn't switch to \(target.name). Choose it in the menu bar's Input menu.")
        }
        return nil
    }
}

@MainActor
private final class SystemKeyboardSources: NSObject, KeyboardSourceProvider {
    var onChange: (() -> Void)?

    override init() {
        super.init()
        let center = DistributedNotificationCenter.default()
        let names = [kTISNotifySelectedKeyboardInputSourceChanged, kTISNotifyEnabledKeyboardInputSourcesChanged]
        for case let name? in names {
            center.addObserver(self, selector: #selector(changed(_:)), name: Notification.Name(name as String),
                               object: nil, suspensionBehavior: .deliverImmediately)
        }
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func changed(_ notification: Notification) {
        onChange?()
    }

    var current: KeyboardSource? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return describe(source)
    }

    var available: [KeyboardSource] {
        keyboards().compactMap(describe)
    }

    func select(id: String) -> OSStatus {
        guard let source = keyboards().first(where: { property($0, kTISPropertyInputSourceID) == id }) else {
            return OSStatus(paramErr)
        }
        return TISSelectInputSource(source)
    }

    private func keyboards() -> [TISInputSource] {
        let filter: [String: Any] = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
            kTISPropertyInputSourceIsSelectCapable as String: true
        ]
        return TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource] ?? []
    }

    private func describe(_ source: TISInputSource) -> KeyboardSource? {
        guard let id: String = property(source, kTISPropertyInputSourceID), !id.isEmpty else { return nil }
        return KeyboardSource(id: id, name: property(source, kTISPropertyLocalizedName) ?? id,
                              languages: property(source, kTISPropertyInputSourceLanguages) ?? [])
    }

    private func property<T>(_ source: TISInputSource, _ key: CFString) -> T? {
        guard let raw = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<AnyObject>.fromOpaque(raw).takeUnretainedValue() as? T
    }
}
