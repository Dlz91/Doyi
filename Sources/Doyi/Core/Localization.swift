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

    static func use(_ language: Preferences.Language) {
        let localized =
            language == .system
            ? nil : bundle.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:))
        activeBundle.withLock { $0 = localized ?? bundle }
    }

    static func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = activeBundle.withLock { $0 }.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? format : String(format: format, arguments: arguments)
    }
}
