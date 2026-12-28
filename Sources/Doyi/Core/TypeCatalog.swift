import Foundation
import UniformTypeIdentifiers

enum TypeCatalog {
    static let popular = "pdf md txt docx xlsx pptx jpg png gif webp mp4 mkv mp3 zip json html".components(
        separatedBy: " ")

    private static let dotfileTitles = [
        "gitignore": "Git Ignore Rules", "gitattributes": "Git Attributes",
        "gitconfig": "Git Configuration", "gitmodules": "Git Submodules",
    ]

    // Search these as suffixes, but distinguish them from standalone dotfiles in the UI.
    static let dotfileExtensions = Set(dotfileTitles.keys).union([
        "gitkeep", "git-blame-ignore-revs", "hgignore", "ignore", "rgignore", "fdignore", "agignore",
        "env", "envrc", "editorconfig", "dockerignore", "containerignore", "vscodeignore",
        "npmrc", "npmignore", "yarnrc", "yarnignore", "nvmrc", "node-version",
        "babelrc", "browserslistrc", "eslintrc", "eslintignore", "prettierrc", "prettierignore",
        "stylelintrc", "stylelintignore", "postcssrc", "lintstagedrc", "watchmanconfig",
        "profile", "bashrc", "bash_profile", "bash_logout", "bash_aliases", "inputrc",
        "zshrc", "zshenv", "zprofile", "zlogin", "zlogout", "vimrc", "gvimrc", "screenrc", "exrc", "ripgreprc",
        "python-version", "ruby-version", "tool-versions", "flake8", "coveragerc", "pypirc", "gemrc", "codespellrc",
        "swiftformat", "clang-format", "clang-tidy", "bazelrc", "htaccess", "htpasswd", "netrc", "curlrc", "wgetrc",
    ])

    static func extensionPrefix(_ input: String) -> String? {
        let pattern = input.first == "*" ? input.dropFirst() : input[...]
        guard let dot = pattern.first, ".。．".contains(dot) else { return nil }
        return pattern.dropFirst().lowercased()
    }

    static func normalize(_ input: String, scheme: Bool) -> String? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if scheme {
            if s.hasSuffix("://") { s.removeLast(3) } else if s.hasSuffix(":") { s.removeLast() }
            guard s.range(of: "^[a-z][a-z0-9+.-]{0,62}$", options: .regularExpression) != nil,
                !["file", "data", "javascript", "about"].contains(s)
            else { return nil }
        } else {
            s = extensionPrefix(s) ?? s
            guard !s.isEmpty, s.count <= 40,
                s.allSatisfy({ $0.isLetter || $0.isNumber || "-_+".contains($0) })
            else { return nil }
        }
        return s
    }

    static func allowed(_ t: UTType) -> Bool {
        !t.conforms(to: .directory) && !t.conforms(to: .application)
            && ![
                UTType.data, .item, .content, .text, .image, .movie, .audio, .archive, .executable, .folder, .directory,
                .application, .applicationBundle, .bundle,
            ].contains(t)
    }

    static func fileTypes(for ext: String) -> [UTType] {
        let types = UTType.types(tag: ext, tagClass: .filenameExtension, conformingTo: nil).filter(allowed)
        // A data-only lookup can invent a dynamic type for a known directory or app.
        guard !types.isEmpty, !types.contains(where: { $0.conforms(to: .data) }) else { return types }
        // Match the type macOS assigns to an ordinary file, even when an app
        // declares another type for the same tag without declaring data conformance.
        let files = UTType.types(tag: ext, tagClass: .filenameExtension, conformingTo: .data).filter(allowed)
        return files + types.filter { !$0.isDynamic && !files.contains($0) }
    }

    static func file(_ t: UTType, ext: String, fallback: Group = .other) -> Entry {
        let group = Group.identify(t, fallback: fallback)
        var tags = [ext]
        for tag in t.tags[.filenameExtension] ?? [] {
            if let s = normalize(tag, scheme: false), !tags.contains(s) { tags.append(s) }
        }
        let title: String
        switch t.identifier {
        case "org.openxmlformats.wordprocessingml.document": title = L10n.text("Word Document")
        case "org.openxmlformats.spreadsheetml.sheet": title = L10n.text("Excel Workbook")
        case "org.openxmlformats.presentationml.presentation": title = L10n.text("PowerPoint Presentation")
        case "public.comma-separated-values-text": title = L10n.text("CSV Spreadsheet")
        case "com.adobe.pdf": title = L10n.text("PDF Document")
        case "public.plain-text": title = L10n.text("Plain Text")
        case "public.jpeg": title = L10n.text("JPEG Image")
        case "public.png": title = L10n.text("PNG Image")
        case "com.compuserve.gif": title = L10n.text("GIF Image")
        case "org.webmproject.webp": title = L10n.text("WebP Image")
        case "public.mpeg-4": title = L10n.text("MPEG-4 Video")
        case "public.mpeg-4-audio": title = L10n.text("MPEG-4 Audio")
        case "public.mp3": title = L10n.text("MP3 Audio")
        case "public.zip-archive": title = L10n.text("ZIP Archive")
        case "public.json": title = L10n.text("JSON Document")
        case "public.html": title = L10n.text("HTML Document")
        case "net.daringfireball.markdown": title = L10n.text("Markdown Document")
        default:
            if let key = dotfileTitles[ext] {
                title = L10n.text(key)
            } else {
                title =
                    t.isDynamic
                    ? ext.uppercased() + L10n.text(" File")
                    : (t.localizedDescription ?? ext.uppercased() + L10n.text(" File"))
            }
        }
        return Entry(id: .type(t.identifier), group: group, title: title, tags: tags)
    }

    static func build(
        extra: [String], schemes: [String], discovered: AppDeclarations = AppDeclarations(), quick: Bool = false
    ) -> [Entry] {
        var rows = [Entry]()
        var positions = [Target: Int]()
        var seen = Set<String>()
        for group in Group.allCases where group != .links {
            var names = group.examples.components(separatedBy: " ")
            if group == .other && !quick { names += extra + discovered.extensions.sorted() }
            // A secondary tag may resolve to a different file type than the primary tag.
            var index = 0
            while index < names.count {
                let ext = names[index]
                index += 1
                guard !quick || popular.contains(ext), seen.insert(ext).inserted else { continue }
                for t in fileTypes(for: ext) {
                    let id = Target.type(t.identifier)
                    if let i = positions[id] {
                        if !rows[i].tags.contains(ext) { rows[i].tags.append(ext) }
                    } else {
                        positions[id] = rows.count
                        let row = file(t, ext: ext, fallback: group)
                        rows.append(row)
                        if !quick { names.append(contentsOf: row.tags.dropFirst()) }
                    }
                }
            }
        }
        var counts = [String: Int]()
        for row in rows { for tag in row.tags { counts[tag, default: 0] += 1 } }
        for i in rows.indices { rows[i].ambiguous = rows[i].tags.contains { counts[$0, default: 0] > 1 } }

        if quick { return rows }
        var found = Set<String>()
        for raw in Group.links.examples.components(separatedBy: " ") + schemes + discovered.schemes.sorted() {
            guard let scheme = normalize(raw, scheme: true), found.insert(scheme).inserted else { continue }
            rows.append(Entry(id: .scheme(scheme), group: .links, title: SchemeCatalog.title(scheme), tags: []))
        }
        return rows
    }
}
