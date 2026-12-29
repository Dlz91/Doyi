import AppKit

struct Preferences: Equatable, Sendable {
    enum Language: String, CaseIterable, Codable, Sendable {
        case system
        case chinese = "zh-Hans"
        case english = "en"

        var title: String {
            switch self {
            case .system: L10n.text("Follow System")
            case .chinese: "简体中文"
            case .english: "English"
            }
        }
    }

    enum Theme: String, CaseIterable, Codable, Sendable {
        case system, light, dark

        var title: String {
            switch self {
            case .system: L10n.text("Follow System")
            case .light: L10n.text("Light")
            case .dark: L10n.text("Dark")
            }
        }

        var appearance: NSAppearance? {
            switch self {
            case .system: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
        }
    }

    static let defaultBackupLimit = 5
    static let backupLimits = 1...100

    var language: Language = .system
    var theme: Theme = .system
    var showInMenuBar = true
    var automaticLightweight = true
    var experimentalFeatures = false
    var backupLimit = defaultBackupLimit

    init() {}

    init(defaults: UserDefaults) {
        language = Language(rawValue: defaults.string(forKey: "language") ?? "") ?? .system
        theme = Theme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .system
        showInMenuBar = defaults.object(forKey: "showInMenuBar") as? Bool ?? true
        let limit = defaults.integer(forKey: "backupLimit")
        if Self.backupLimits.contains(limit) { backupLimit = limit }
        experimentalFeatures = defaults.bool(forKey: "experimentalFeatures")
        automaticLightweight = defaults.object(forKey: "automaticLightweight") as? Bool ?? true
    }

    func save(to defaults: UserDefaults) {
        defaults.set(language.rawValue, forKey: "language")
        defaults.set(theme.rawValue, forKey: "theme")
        defaults.set(showInMenuBar, forKey: "showInMenuBar")
        defaults.set(backupLimit, forKey: "backupLimit")
        defaults.set(experimentalFeatures, forKey: "experimentalFeatures")
        defaults.set(automaticLightweight, forKey: "automaticLightweight")
    }
}
