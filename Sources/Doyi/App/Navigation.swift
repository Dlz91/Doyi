import Foundation

enum Page: Hashable {
    case favorites, files, apps, history
    case category(Group)

    var title: String {
        switch self {
        case .favorites: L10n.text("Favorites")
        case .files: L10n.text("All Files")
        case .apps: L10n.text("Applications")
        case .history: L10n.text("History")
        case .category(let g): g.title
        }
    }

    var icon: String {
        switch self {
        case .favorites: "star"
        case .files: "doc.on.doc"
        case .apps: "macwindow.on.rectangle"
        case .history: "clock.arrow.circlepath"
        case .category(let g): g.icon
        }
    }
}

enum Modal: Identifiable {
    case add
    case replace(ApplicationGroup)
    case inspect(FileInfo)
    case choose([Entry])
    case undo([Change])
    case restoreDefaults([Change])
    var id: String {
        switch self {
        case .add: "add"
        case .replace: "replace"
        case .inspect: "inspect"
        case .choose: "choose"
        case .undo: "undo"
        case .restoreDefaults: "restoreDefaults"
        }
    }
}

struct ApplicationGroup: Identifiable {
    let id: URL
    let entries: [Entry]
    let name: String
}
