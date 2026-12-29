import Foundation
import os

enum L10n {
    #if SWIFT_PACKAGE
        private static let bundle = Bundle.module
    #else
        private static let bundle = Bundle.main
    #endif

    // The background file catalog and the window can both request translations.
    private static let activeBundle = OSAllocatedUnfairLock(initialState: bundle)

    // Preserve the original preference order for switching back to Follow System in this session.
    private static let systemLanguages = UserDefaults.standard.stringArray(forKey: "AppleLanguages") ?? []

    // AppKit reads the localized bundle name when the application starts. Keep this override process-local.
    static func prepareForLaunch(_ language: Preferences.Language) {
        guard language != .system else { return }
        let defaults = UserDefaults.standard
        var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments["AppleLanguages"] = [language.rawValue] + systemLanguages.filter { $0 != language.rawValue }
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }

    static func use(_ language: Preferences.Language) {
        let code =
            language == .system
            ? Bundle.preferredLocalizations(from: bundle.localizations, forPreferences: systemLanguages).first
            : language.rawValue
        let localized = code.flatMap { bundle.path(forResource: $0, ofType: "lproj") }.flatMap(Bundle.init(path:))
        activeBundle.withLock { $0 = localized ?? bundle }
    }

    static func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = activeBundle.withLock { $0 }.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? format : String(format: format, arguments: arguments)
    }
}
