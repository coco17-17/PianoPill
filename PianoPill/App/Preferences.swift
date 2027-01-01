import Combine
import Foundation

enum HandleSize: String, CaseIterable {
    case small, medium, large

    var size: CGSize {
        switch self {
        case .small: CGSize(width: 32, height: 82)
        case .medium: CGSize(width: 36, height: 100)
        case .large: CGSize(width: 40, height: 118)
        }
    }

    var title: String {
        switch self {
        case .small: L10n.text("小", "Small")
        case .medium: L10n.text("中", "Medium")
        case .large: L10n.text("大", "Large")
        }
    }
}

@MainActor
final class Preferences: ObservableObject {
    private let defaults: UserDefaults
    var darkMode: Bool {
        didSet { defaults.set(darkMode, forKey: "darkMode") }
    }
    @Published var size: HandleSize {
        didSet {
            defaults.set(size.rawValue, forKey: "pillSize")
            if oldValue != size { onResize?() }
        }
    }
    @Published var autoKeyboard: Bool {
        didSet {
            defaults.set(autoKeyboard, forKey: "autoKeyboard")
            if oldValue != autoKeyboard { onAutoKeyboard?() }
        }
    }
    var dockedEdge: DockEdge? {
        get { defaults.string(forKey: "dockedEdge").flatMap(DockEdge.init) }
        set { defaults.set(newValue?.rawValue, forKey: "dockedEdge") }
    }
    @Published var split: Bool {
        didSet {
            defaults.set(split, forKey: "splitKeyboard")
            if oldValue != split { onSplit?() }
        }
    }
    @Published var voiceMode: VoiceMode {
        didSet { defaults.set(voiceMode.rawValue, forKey: "voiceMode") }
    }
    @Published var voiceBinding: VoiceBinding {
        didSet {
            defaults.set(Int(voiceBinding.keyCode), forKey: "voiceKey")
            defaults.set(voiceBinding.flags.rawValue, forKey: "voiceModifiers")
        }
    }
    var onAutoKeyboard: (() -> Void)?
    var onResize: (() -> Void)?
    var onSplit: (() -> Void)?

    var center: CGPoint? {
        get {
            guard let xy = defaults.array(forKey: "pillCenter") as? [Double],
                  xy.count == 2, xy.allSatisfy(\.isFinite) else { return nil }
            return CGPoint(x: xy[0], y: xy[1])
        }
        set {
            defaults.set(newValue.map { [Double($0.x), Double($0.y)] }, forKey: "pillCenter")
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        darkMode = defaults.bool(forKey: "darkMode")
        size = defaults.string(forKey: "pillSize").flatMap(HandleSize.init) ?? .medium
        autoKeyboard = defaults.object(forKey: "autoKeyboard") as? Bool ?? true
        split = defaults.bool(forKey: "splitKeyboard")
        voiceMode = defaults.string(forKey: "voiceMode").flatMap(VoiceMode.init) ?? .dictation
        voiceBinding = VoiceBinding.restore(from: defaults)
    }
}
