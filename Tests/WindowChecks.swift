import AppKit
import UniformTypeIdentifiers

extension Checks {
    @MainActor static func checkWindow() async throws {
        let mock = SimulatedService()
        let old = URL(fileURLWithPath: "/Fake/A.app")
        let new = URL(fileURLWithPath: "/Fake/B.app")
        let jpg = Entry(id: .type("public.jpeg"), group: .images, title: "JPEG", tags: ["jpg", "jpeg"], app: old)
        let pdf = Entry(id: .type("com.adobe.pdf"), group: .documents, title: "PDF", tags: ["pdf"], app: new)
        let domain = "DoyiChecks." + UUID().uuidString
        let prefs = UserDefaults(suiteName: domain)!
        defer { prefs.removePersistentDomain(forName: domain) }
        let model = AssociationModel(service: mock, defaults: prefs)
        // Exercise the AppKit controls offscreen. All mutations use the simulated service.
        let frame = NSRect(origin: .zero, size: Layout.windowSize)
        let window = NSWindow(
            contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        let content = MainView(frame: frame, model: model)
        window.contentView = content
        content.layoutSubtreeIfNeeded()
        let sidebar = content.subviews.compactMap { $0 as? Sidebar }.first!
        let buttons = sidebar.subviews.compactMap { $0 as? NSButton }
        precondition(buttons.count == 13 && buttons.allSatisfy { $0.image != nil })
        buttons.first { $0.title == Page.favorites.title }!.performClick(nil)
        precondition(model.page == .favorites)
        content.switchSidebar()
        precondition(sidebar.isHidden)
        content.switchSidebar()
        precondition(!sidebar.isHidden)
        let root = content.superview!
        let point = content.convert(NSPoint(x: 166, y: 18), to: nil)
        let toggle = root.hitTest(point) as? NSButton
        precondition(toggle?.action == #selector(MainView.switchSidebar))
        print("PASS sidebar navigation and visibility")

        mock.seed(jpg.id, old)
        mock.seed(pdf.id, new)
        let calls = mock.calls
        let sheet = ChangeSheet(model: model, modal: .choose([jpg, pdf]))
        let list = sheet.contentView!.subviews.compactMap { $0 as? ItemList }.first!
        for _ in 0..<100 where list.items.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        precondition(list.items.count == 2)
        list.items.first!.action?()
        precondition(list.items.count == 2 && list.items.allSatisfy { $0.checked == true && $0.app != nil })
        func press(_ title: String, on window: NSWindow) {
            let buttons = window.contentView!.subviews.compactMap { $0 as? NSButton }
            let button = buttons.first { $0.title == title && !$0.isHidden }!
            precondition(button.isEnabled)
            button.performClick(nil)
        }
        press(L10n.text("Clear All"), on: sheet)
        precondition(list.items.allSatisfy { $0.checked == false })
        press(L10n.text("Select All"), on: sheet)
        list.items[1].action?()
        precondition(list.items.map(\.checked) == [true, false] && mock.calls == calls)
        press(L10n.text("Apply Changes"), on: sheet)
        for _ in 0..<100 where list.items.first?.trailing != ResultState.verified.message {
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(mock.calls == calls + 1 && mock.current(pdf.id) == new)
        precondition(list.items.first?.trailing == ResultState.verified.message)
        let reverse = model.history.first!.changes.compactMap(\.reverse)
        precondition(reverse.map(\.id) == [jpg.id])
        let undoSheet = ChangeSheet(model: model, modal: .undo(reverse))
        press(L10n.text("Undo Changes"), on: undoSheet)
        for _ in 0..<100 where mock.current(jpg.id) != old { try await Task.sleep(for: .milliseconds(10)) }
        precondition(mock.current(jpg.id) == old && mock.calls == calls + 2)
        for _ in 0..<100 where model.changes.isBusy { try await Task.sleep(for: .milliseconds(10)) }
        precondition(!model.changes.isBusy)
        print("PASS simulated AppKit preview, clear all, select all, exclude, apply and undo")
        let delegate = DoyiApp(model: model)
        let stopSheet = ChangeSheet(model: model, modal: .choose([jpg, pdf]))
        let review = stopSheet.contentView!.subviews.compactMap { $0 as? ItemList }.first!
        for _ in 0..<100 where review.items.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        review.items.first!.action?()
        press(L10n.text("Apply Changes"), on: stopSheet)
        precondition(delegate.applicationShouldTerminate(.shared) == .terminateCancel)
        precondition(!delegate.windowShouldClose(window))
        press(L10n.text("Stop After Current"), on: stopSheet)
        precondition(delegate.applicationShouldTerminate(.shared) == .terminateCancel)
        for _ in 0..<100 where review.items.first?.trailing.isEmpty == true {
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(mock.calls == calls + 2 && review.items.allSatisfy { $0.trailing == L10n.text("Skipped") })
        precondition(delegate.applicationShouldTerminate(.shared) == .terminateNow)
        print("PASS stop before the first pending change and quit protection")
    }
}
