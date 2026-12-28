import AppKit

@MainActor private enum SchemeIcon {
    private static let palette: [NSColor] = [
        .leaf, .systemBlue, .systemIndigo, .systemPurple, .systemOrange, .systemPink,
    ]

    static func image(_ scheme: String) -> NSImage {
        let key = SchemeCatalog.iconKey(scheme)
        let (name, tint): (String, NSColor) =
            switch key {
            case "https": ("lock.fill", .leaf)
            case "http": ("globe", .systemBlue)
            case "mailto", "message", "mail-pref-pane": ("envelope.fill", .systemIndigo)
            case "webcal": ("calendar", .systemRed)
            case "magnet": ("link", .systemPurple)
            case "ssh", "telnet", "claude-cli", "termius": ("terminal", .systemIndigo)
            case "ftp": ("folder.fill", .systemOrange)
            case "sftp", "ftps": ("lock.doc", .leaf)
            case "sms", "im", "wechat": ("message.fill", .systemGreen)
            case "tel", "facetime-audio": ("phone.fill", .leaf)
            case "facetime": ("video.fill", .systemGreen)
            case "maps", "geo", "findmy": ("map.fill", .systemBlue)
            case "news", "applenews": ("newspaper", .systemRed)
            case "addressbook", "contacts", "contacts-sensitive": ("person.crop.circle", .systemIndigo)
            case "otpauth", "otpauth-migration": ("key.fill", .systemOrange)
            case "applenotes": ("note.text", .systemOrange)
            case "dict", "itms-books": ("book.fill", .systemRed)
            case "irc", "feishu", "dingtalk", "telegram": ("bubble.left.and.bubble.right.fill", .systemPurple)
            case "feed", "podcast": ("dot.radiowaves.left.and.right", .systemOrange)
            case "vnc": ("desktopcomputer", .systemIndigo)
            case "smb", "afp", "nfs": ("network", .systemBlue)
            case "git", "x-github-client": ("arrow.triangle.branch", .systemPurple)
            case "vscode", "idea", "codex", "zed": ("chevron.left.forwardslash.chevron.right", .systemBlue)
            case "music", "itms", "itals", "itunes", "itsradio", "daap": ("music.note", .systemPink)
            case "settings-navigation", "apconfig", "apupdate": ("gearshape.fill", .systemIndigo)
            case "com.apple.tv", "com.apple.watchlist", "videos": ("play.tv.fill", .systemPurple)
            case "google-chrome", "microsoft-edge": ("globe", .systemBlue)
            case "weather": ("cloud.sun.fill", .systemBlue)
            case "stocks": ("chart.line.uptrend.xyaxis", .leaf)
            case "x-apple-reminderkit": ("checklist", .systemOrange)
            case "spotlight": ("magnifyingglass", .systemIndigo)
            case "itms-apps", "itms-messages": ("bag.fill", .systemBlue)
            case "shortcuts", "raycast": ("bolt.fill", .systemOrange)
            case "photos", "cloudphoto", "imageplayground.open": ("photo.fill", .systemGreen)
            case "mysql", "mariadb", "postgres", "microsoftsqlserver", "mongodb", "redis", "cockroach",
                "greenplum", "oracle", "redshift", "snowflake", "vertica":
                ("cylinder.split.1x2.fill", .systemBlue)
            default: ("link", palette[key.utf8.reduce(0) { $0 + Int($1) } % palette.count])
            }
        let glyph = (symbol(name, size: 15) ?? symbol("link", size: 15))?
            .withSymbolConfiguration(.init(paletteColors: [tint]))
        return NSImage(size: NSSize(width: 32, height: 36), flipped: false) { bounds in
            let badge = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 3), xRadius: 8, yRadius: 8)
            tint.withAlphaComponent(0.12).setFill()
            badge.fill()
            guard let glyph else { return false }
            let size = glyph.size
            let scale = min(21 / size.width, 18 / size.height)
            let width = (size.width * scale).rounded()
            let height = (size.height * scale).rounded()
            glyph.draw(
                in: NSRect(
                    x: bounds.midX - width / 2, y: bounds.midY - height / 2,
                    width: width, height: height))
            return true
        }
    }
}

// A folded document with a format tab, drawn at the display's native scale.
@MainActor enum TypeIcon {
    static func image(_ item: Entry) -> NSImage {
        if case .scheme(let scheme) = item.id { return SchemeIcon.image(scheme) }
        let ext = (item.tags.first ?? "").uppercased()
        let color: NSColor =
            switch ext {
            case "PDF": .systemRed
            case "XLSX", "XLS", "CSV", "NUMBERS": .systemGreen
            case "PPTX", "PPT", "KEY": .systemOrange
            case "MD", "MKV": .systemIndigo
            case "TXT", "RTF": .systemGray
            case "PNG": .systemBlue
            case "GIF": .systemPink
            default: item.group.color
            }
        let caption = String(ext.prefix(4))
        return NSImage(size: NSSize(width: 32, height: 36), flipped: false) { _ in
            let page = NSBezierPath()
            page.move(to: .init(x: 5, y: 6))
            page.curve(to: .init(x: 9, y: 2), controlPoint1: .init(x: 5, y: 3), controlPoint2: .init(x: 6, y: 2))
            page.line(to: .init(x: 25, y: 2))
            page.curve(to: .init(x: 29, y: 6), controlPoint1: .init(x: 28, y: 2), controlPoint2: .init(x: 29, y: 3))
            page.line(to: .init(x: 29, y: 25))
            page.line(to: .init(x: 20, y: 34))
            page.line(to: .init(x: 9, y: 34))
            page.curve(to: .init(x: 5, y: 30), controlPoint1: .init(x: 6, y: 34), controlPoint2: .init(x: 5, y: 33))
            page.close()
            color.withAlphaComponent(0.13).setFill()
            page.fill()
            color.withAlphaComponent(0.48).setStroke()
            page.lineWidth = 0.8
            page.stroke()
            let fold = NSBezierPath()
            fold.move(to: .init(x: 20, y: 34))
            fold.line(to: .init(x: 20, y: 28))
            fold.curve(to: .init(x: 23, y: 25), controlPoint1: .init(x: 20, y: 26), controlPoint2: .init(x: 21, y: 25))
            fold.line(to: .init(x: 29, y: 25))
            fold.close()
            color.withAlphaComponent(0.55).setFill()
            fold.fill()
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: 1, y: 7, width: 27, height: 13), xRadius: 3, yRadius: 3).fill()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: caption.count > 3 ? 7.3 : 8.8, weight: .bold),
                .foregroundColor: NSColor.white,
            ]
            let size = (caption as NSString).size(withAttributes: attrs)
            (caption as NSString).draw(
                at: NSPoint(x: 14.5 - size.width / 2, y: 13.5 - size.height / 2), withAttributes: attrs)
            return true
        }
    }
}
