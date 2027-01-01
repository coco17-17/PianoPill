import Combine
import Foundation

enum PillSize: String, CaseIterable {
    case small, medium, large

    var size: CGSize {
        switch self {
        case .small: CGSize(width: 176, height: 54)
        case .medium: CGSize(width: 194, height: 62)
        case .large: CGSize(width: 216, height: 68)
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
    let layout: WheelLayout
    @Published var size: PillSize {
        didSet {
            defaults.set(size.rawValue, forKey: "pillSize")
            if oldValue != size { onResize?() }
        }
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
        size = defaults.string(forKey: "pillSize").flatMap(PillSize.init) ?? .medium
        split = defaults.bool(forKey: "splitKeyboard")
        voiceMode = defaults.string(forKey: "voiceMode").flatMap(VoiceMode.init) ?? .dictation
        voiceBinding = VoiceBinding.restore(from: defaults)
        layout = WheelLayout(saved: defaults.dictionary(forKey: "wheelActions") as? [String: String])
        defaults.set(layout.saved, forKey: "wheelActions")
    }
}
