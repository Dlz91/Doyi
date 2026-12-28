import Foundation
import UniformTypeIdentifiers

// Use only public bundle declarations. Never enumerate documents or start applications.
struct AppDeclarations: Sendable {
    private(set) var extensions = Set<String>()
    private(set) var schemes = Set<String>()

    mutating func include(_ info: [String: Any]) {
        func strings(_ value: Any?) -> [String] {
            if let s = value as? String { return [s] }
            return value as? [String] ?? []
        }
        func addTags(_ tags: [String]) {
            for tag in tags {
                if let s = TypeCatalog.normalize(tag, scheme: false) { extensions.insert(s) }
            }
        }
        for doc in info["CFBundleDocumentTypes"] as? [[String: Any]] ?? [] {
            addTags(strings(doc["CFBundleTypeExtensions"]))
            for id in strings(doc["LSItemContentTypes"]) {
                if let type = UTType(id), TypeCatalog.allowed(type) {
                    addTags(type.tags[.filenameExtension] ?? [])
                }
            }
        }
        for key in ["UTExportedTypeDeclarations", "UTImportedTypeDeclarations"] {
            for item in info[key] as? [[String: Any]] ?? [] {
                let tags = item["UTTypeTagSpecification"] as? [String: Any]
                addTags(strings(tags?["public.filename-extension"]))
            }
        }
        for item in info["CFBundleURLTypes"] as? [[String: Any]] ?? [] {
            for value in strings(item["CFBundleURLSchemes"]) {
                if let scheme = TypeCatalog.normalize(value, scheme: true) { schemes.insert(scheme) }
            }
        }
    }

    static func discover() -> Self {
        let fm = FileManager.default
        let roots = [
            URL(fileURLWithPath: "/Applications"), URL(fileURLWithPath: "/System/Applications"),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
        ]
        var result = Self()
        for root in roots + roots.map({ $0.appendingPathComponent("Utilities") }) {
            let children = try? fm.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            for url in children ?? [] where url.pathExtension == "app" {
                if Task.isCancelled { return result }
                autoreleasepool {
                    let plist = url.appendingPathComponent("Contents/Info.plist")
                    guard let data = try? Data(contentsOf: plist, options: .mappedIfSafe),
                        let info = try? PropertyListSerialization.propertyList(from: data, format: nil)
                            as? [String: Any]
                    else { return }
                    result.include(info)
                }
            }
        }
        return result
    }
}
