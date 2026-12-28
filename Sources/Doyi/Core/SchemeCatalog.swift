import Foundation

// Families are for display only. Every registered scheme keeps its own system association.
enum SchemeCatalog {
    private struct Family {
        let key: String
        let localizedTitle: @Sendable () -> String
        var title: String { localizedTitle() }
    }

    private static let families: [String: Family] = {
        var result = [String: Family]()
        func add(_ names: String, _ title: @autoclosure @escaping @Sendable () -> String) {
            let keys = names.components(separatedBy: " ")
            let family = Family(key: keys[0], localizedTitle: title)
            for key in keys { result[key] = family }
        }
        add("https http", L10n.text("Web Browsing"))
        add("mailto", L10n.text("Email"))
        add("webcal webcals ical", L10n.text("Calendar"))
        add("magnet", L10n.text("Magnet Links"))
        add("ssh", L10n.text("Secure Shell"))
        add("ftp ftps", L10n.text("File Transfer"))
        add("sftp", L10n.text("Secure File Transfer"))
        add("sms smsto", L10n.text("Text Messages"))
        add("tel phone-tel", L10n.text("Phone"))
        add("facetime facetime-group facetime-open-link", L10n.text("Video Calls"))
        add("facetime-audio phone-facetime-audio", L10n.text("Audio Calls"))
        add("maps map mapitem", L10n.text("Maps"))
        add("news nntp", L10n.text("Newsgroups"))
        add("irc ircs", L10n.text("IRC Chat"))
        add("feed feeds rss", L10n.text("News Feeds"))
        add("vnc", L10n.text("Screen Sharing"))
        add("smb", L10n.text("Network Shares"))
        add("x-github-client", "GitHub Desktop")
        add("vscode vscode-insiders", "Visual Studio Code")
        add("applenews applenewss", "Apple News")
        add("applenotes notes", L10n.text("Notes"))
        add("addressbook", L10n.text("Contacts"))
        add("contacts-sensitive", L10n.text("Sensitive Contacts"))
        add("apconfig", L10n.text("AirPort Configuration"))
        add("apupdate", L10n.text("AirPort Update"))
        add("com.apple.tv", "Apple TV")
        add("com.apple.watchlist", L10n.text("Watchlist"))
        add("com.tinyapp.tableplus", "TablePlus")
        add("daap", L10n.text("Audio Sharing"))
        add("dbx", "DBX")
        add("fontbook", L10n.text("Font Book"))
        add("games", L10n.text("Games"))
        add("help", L10n.text("Help"))
        add("x-apple-tips", L10n.text("Tips"))
        add("x-apple-reminderkit", L10n.text("Reminders"))
        add("mail-pref-pane", L10n.text("Mail Settings"))
        add("message", L10n.text("Mail Messages"))
        add("mobilephone-recents", L10n.text("Recent Calls"))
        add("moments", L10n.text("Journal"))
        add("photos photos-navigation", L10n.text("Photo Navigation"))
        add("cloudphoto", L10n.text("Cloud Photos"))
        add("itsradio itunesradio", L10n.text("Music Radio"))
        add("stocks", L10n.text("Stocks"))
        add("weather", L10n.text("Weather"))
        add("videos", L10n.text("Video Playback"))
        add("spotlight", L10n.text("Spotlight Search"))
        add("telnet", L10n.text("Remote Terminal"))
        add("x-man-page", L10n.text("Manual Pages"))
        add("google-chrome", "Google Chrome")
        add("microsoft-edge", "Microsoft Edge")
        add("otpauth apple-otpauth", L10n.text("One-Time Passwords"))
        add("otpauth-migration apple-otpauth-migration", L10n.text("Transfer Passwords"))
        add("dict x-dictionary", L10n.text("Dictionary Lookup"))
        add("findmy findmyfriends", L10n.text("Find My"))
        add("itms-apps itms-appss macappstore macappstores", "App Store")
        add("itms-books itms-bookss ibooks", L10n.text("Apple Books"))
        add("itms-messages itms-messagess", L10n.text("Messages Store"))
        add("itms itmss", "iTunes Store")
        add("music musics", "Apple Music")
        add("itals italss", L10n.text("Music Links"))
        add("itls itlss", L10n.text("Media Links"))
        add("itvls itvlss", L10n.text("TV Links"))
        add("podcast podcasts pcast itms-podcasts", L10n.text("Podcasts"))
        add("shortcuts shortcuts-production workflow", L10n.text("Shortcuts"))
        add("settings-navigation x-apple.systempreferences", L10n.text("System Settings"))
        add("im imessage ichat messages", L10n.text("Instant Messaging"))
        add("feishu feishu-open x-feishu lark", L10n.text("Feishu / Lark"))
        add("wechat weixin xweixin", L10n.text("WeChat"))
        add("telegram tg", L10n.text("Telegram Messages"))
        add("dingtalk", L10n.text("DingTalk"))
        add("raycast raycast-x com.raycast com.raycast-x", L10n.text("Raycast Commands"))
        add("clash clash-verge", "Clash Verge")
        add("imageplayground.open imageplayground.open-image", "Image Playground")
        add("freeform com.apple.apps.freeform-edit-in", L10n.text("Freeform"))
        for (names, label) in [
            ("postgres postgresql", "PostgreSQL"), ("microsoftsqlserver sqlserver", "SQL Server"),
            ("mysql", "MySQL"), ("mariadb", "MariaDB"), ("redis", "Redis"), ("mongodb", "MongoDB"),
            ("cockroach", "CockroachDB"), ("greenplum", "Greenplum"), ("oracle", "Oracle"),
            ("redshift", "Redshift"), ("snowflake", "Snowflake"), ("vertica", "Vertica"),
        ] {
            let keys = names.components(separatedBy: " ").flatMap { [$0, $0 + "+ssh"] }
            add(keys.joined(separator: " "), label + L10n.text(" Database"))
        }
        return result
    }()

    static func title(_ scheme: String) -> String {
        if scheme == "https" { return L10n.text("Secure Web") }
        if scheme == "http" { return L10n.text("Web") }
        if let family = families[scheme] { return family.title }
        let name = scheme.split(separator: ".").last.map(String.init) ?? scheme
        return name.replacingOccurrences(of: "-", with: " ").capitalized + L10n.text(" Link")
    }

    static func iconKey(_ scheme: String) -> String {
        if scheme == "http" || scheme == "ftps" { return scheme }
        return families[scheme]?.key ?? scheme
    }

    static func grouped(_ entries: [Entry]) -> [Entry] {
        struct Key: Hashable {
            let family: String
            let app: URL?
        }
        var positions = [Key: Int]()
        var result = [Entry]()
        for item in entries {
            guard let family = families[item.id.raw] else {
                result.append(item)
                continue
            }
            let key = Key(family: family.key, app: item.app)
            if let index = positions[key] {
                if result[index].variants.isEmpty {
                    let first = result[index]
                    result[index].variants = [first]
                    result[index].title = family.title
                }
                if item.id.raw == family.key {
                    result[index].variants.insert(item, at: 0)
                } else {
                    result[index].variants.append(item)
                }
            } else {
                positions[key] = result.count
                result.append(item)
            }
        }
        return result
    }
}
