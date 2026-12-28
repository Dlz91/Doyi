import Foundation

extension Checks {
    static func checkLocalization() throws {
        func translations(_ language: String) throws -> [String: String] {
            let path = "Sources/Doyi/Resources/\(language).lproj/Localizable.strings"
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            guard let strings = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
            else {
                fatalError("Invalid translation table: \(path)")
            }
            return strings
        }

        func placeholders(_ format: String) -> [String] {
            format.matches(of: /%(?:ld|@)/).map { String($0.output) }
        }

        let english = try translations("en")
        let chinese = try translations("zh-Hans")
        precondition(english.keys == chinese.keys, "Mismatched translation keys")
        for (key, value) in english {
            guard let translation = chinese[key], !translation.isEmpty else {
                fatalError("Missing translation: \(key)")
            }
            precondition(placeholders(value) == placeholders(translation), "Invalid format: \(key)")
        }
        print("PASS matching translations and format arguments for", english.count, "strings")
    }
}
