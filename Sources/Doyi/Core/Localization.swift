import Foundation

enum L10n {
    #if SWIFT_PACKAGE
        private static let bundle = Bundle.module
    #else
        private static let bundle = Bundle.main
    #endif

    static func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = bundle.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? format : String(format: format, arguments: arguments)
    }
}
