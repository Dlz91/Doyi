import AppKit

@main
@MainActor
struct Checks {
    static func main() async throws {
        try checkLocalization()
        checkSchemeIcons()
        try await checkCatalog()
        await checkCoordinator()
        if CommandLine.arguments.contains("--system-read") {
            _ = NSApplication.shared
            try await checkSystem()
            try await checkMenu()
            try await checkWindow()
        }
    }
}
