import Foundation
import UniformTypeIdentifiers

enum Group: String, CaseIterable, Sendable {
    case documents, images, video, audio, code, archives, other, links

    var title: String {
        switch self {
        case .documents: L10n.text("Documents")
        case .images: L10n.text("Images")
        case .video: L10n.text("Video")
        case .audio: L10n.text("Audio")
        case .code: L10n.text("Developer")
        case .archives: L10n.text("Archives")
        case .other: L10n.text("Other")
        case .links: L10n.text("URL Schemes")
        }
    }

    var icon: String {
        switch self {
        case .documents: "doc.text"
        case .images: "photo"
        case .video: "film"
        case .audio: "music.note"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .archives: "doc.zipper"
        case .other: "square.grid.2x2"
        case .links: "link"
        }
    }

    var examples: String {
        switch self {
        case .documents:
            "pdf md txt docx xlsx pptx csv rtf doc xls ppt pages numbers key epub mobi azw3 markdown mdx rst text odt ods odp tsv rtfd tex latex djvu org opml eml ics vcf"
        case .images:
            "jpg png gif webp heic svg jpeg avif heif tiff tif bmp ico icns psd ai eps raw dng cr2 cr3 nef arw raf jxl jp2 apng exr sketch"
        case .video: "mp4 mov mkv avi webm m4v flv wmv mpg mpeg ts mts m2ts 3gp vob ogv rmvb m3u8"
        case .audio: "mp3 flac wav m4a aac ogg opus aiff aif alac wma mid midi ape caf m4r mka m3u pls cue"
        case .code:
            "json html js ts css xml yaml yml toml go py java swift log sh php htm jsx tsx mts cts mjs cjs vue svelte scss less c h cpp cc hpp m mm rs rb kt kts sql plist lua zsh fish bash dart cs ini cfg conf properties gradle groovy r scala ex erl hs patch diff graphql wasm proto lock ipynb "
                + TypeCatalog.dotfileExtensions.sorted().joined(separator: " ")
        case .archives: "zip rar 7z tar gz bz2 xz tgz tbz2 zst lz lzma cab cpio jar war"
        case .other: "torrent srt ass vtt sub ttf otf woff woff2 sqlite db"
        case .links:
            "https http mailto webcal magnet ssh ftp sftp sms tel facetime maps news irc ircs feed vnc smb x-github-client vscode"
        }
    }

    static func identify(_ type: UTType, fallback: Group) -> Group {
        if type.conforms(to: .image) { return .images }
        if type.conforms(to: .movie) || type.identifier.contains("transport-stream") { return .video }
        if type.conforms(to: .audio) { return .audio }
        if type.conforms(to: .sourceCode) || type.identifier.lowercased().contains("typescript") { return .code }
        if type.conforms(to: .archive) { return .archives }
        return fallback
    }
}

enum Target: Hashable, Codable, Sendable {
    case type(String)
    case scheme(String)

    var key: String {
        switch self {
        case .type(let id): "type:" + id
        case .scheme(let id): "scheme:" + id
        }
    }

    var raw: String {
        switch self {
        case .type(let id), .scheme(let id): id
        }
    }

    var schemeURL: URL? {
        guard case .scheme(let name) = self else { return nil }
        return URL(string: name + "://example.invalid")
    }
}

struct Entry: Identifiable, Sendable, Equatable {
    let id: Target
    let group: Group
    var title: String
    var tags: [String]
    var ambiguous = false
    var app: URL? { didSet { localizedApp = nil } }
    var localizedApp: String?
    var variants: [Entry] = []

    var members: [Entry] { variants.isEmpty ? [self] : variants }

    var labels: [String] {
        if group == .links { return members.map { $0.id.raw + ":" } }
        return tags.map { "." + $0 }
    }

    var dotfileNames: [String] {
        tags.filter(TypeCatalog.dotfileExtensions.contains).map { "." + $0 }
    }

    var suffixes: String { labels.joined(separator: "   ") }

    var appName: String { localizedApp ?? app.map(displayName) ?? L10n.text("None") }

    func matches(_ text: String) -> Bool {
        if text.isEmpty { return true }
        if let prefix = TypeCatalog.extensionPrefix(text) {
            return tags.contains { $0.hasPrefix(prefix) }
        }
        return [title, id.raw, appName, app?.lastPathComponent ?? "", suffixes, group.title]
            .contains { $0.localizedCaseInsensitiveContains(text) }
    }
}

func displayName(_ url: URL) -> String {
    let name = FileManager.default.displayName(atPath: url.path)
    return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
}
