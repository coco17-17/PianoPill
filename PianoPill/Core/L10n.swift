import Foundation

enum L10n {
    enum Language: String, CaseIterable, Identifiable {
        case system
        case zhHans = "zh-Hans"
        case english = "en"

        var id: String { rawValue }

        var title: String {
            switch self {
            case .system: L10n.text("跟随系统", "System Default")
            case .zhHans: "简体中文"
            case .english: "English"
            }
        }

        func resolved(for preferences: [String]) -> Language {
            guard self == .system else { return self }
            for identifier in preferences {
                switch Locale.Language(identifier: identifier).languageCode?.identifier {
                case "zh": return .zhHans
                case "en": return .english
                default: continue
                }
            }
            return .english
        }
    }

    private static let key = "appLanguage"

    static var language: Language {
        get { UserDefaults.standard.string(forKey: key).flatMap(Language.init(rawValue:)) ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    static var isChinese: Bool {
        let choice = language
        return choice == .system ? choice.resolved(for: Locale.preferredLanguages) == .zhHans : choice == .zhHans
    }

    static func text(_ chinese: String, _ english: String) -> String {
        isChinese ? chinese : english
    }
}
