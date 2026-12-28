import Foundation

enum Releases {
    static let project = URL(string: "https://github.com/Dlz91/Doyi")!
    static let latest = project.appendingPathComponent("releases/latest")
    static var installed: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Dev"
    }

    // GitHub redirects /latest to the newest stable tag. Only request the headers.
    static func availableVersion() async throws -> String? {
        var request = URLRequest(url: latest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = "HEAD"
        let (_, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let url = response.url else {
            throw URLError(.badServerResponse)
        }
        return try newerVersion(at: url, than: installed)
    }

    static func newerVersion(at url: URL, than installed: String) throws -> String? {
        guard url.scheme == "https", url.host == project.host,
            url.deletingLastPathComponent().path == project.path + "/releases/tag"
        else {
            throw URLError(.badServerResponse)
        }
        let tag = url.lastPathComponent
        let version = tag.first == "v" || tag.first == "V" ? String(tag.dropFirst()) : tag
        func components(_ value: String) throws -> [Int] {
            let parts = value.components(separatedBy: ".")
            guard parts.count == 3 else { throw URLError(.cannotParseResponse) }
            return try parts.map {
                guard let number = Int($0), number >= 0 else { throw URLError(.cannotParseResponse) }
                return number
            }
        }
        return try components(installed).lexicographicallyPrecedes(components(version)) ? version : nil
    }
}
