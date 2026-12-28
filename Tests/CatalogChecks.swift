import AppKit
import UniformTypeIdentifiers

extension Checks {
    @MainActor static func checkCatalog() async throws {
        let mock = SimulatedService()
        let old = URL(fileURLWithPath: "/Fake/A.app")
        let new = URL(fileURLWithPath: "/Fake/B.app")
        let third = URL(fileURLWithPath: "/Fake/C.app")
        var jpg = Entry(id: .type("public.jpeg"), group: .images, title: "JPEG", tags: ["jpg", "jpeg"], app: old)
        let pdf = Entry(id: .type("com.adobe.pdf"), group: .documents, title: "PDF", tags: ["pdf"], app: new)
        let link = Entry(id: .scheme("mailto"), group: .links, title: "Email", tags: [], app: nil)
        precondition(TypeCatalog.normalize(" .JPG ", scheme: false) == "jpg")
        precondition(TypeCatalog.normalize(" .tar.gz", scheme: false) == nil)
        precondition(TypeCatalog.normalize("HTTPS://", scheme: true) == "https")
        precondition(TypeCatalog.normalize("file", scheme: true) == nil)
        precondition(!TypeCatalog.allowed(.folder) && !TypeCatalog.allowed(.data))
        var declarations = AppDeclarations()
        declarations.include([
            "CFBundleDocumentTypes": [["CFBundleTypeExtensions": ["*", "abc", "ABC"]]],
            "CFBundleURLTypes": [["CFBundleURLSchemes": ["https", "file"]]],
        ])
        precondition(declarations.extensions == ["abc"] && declarations.schemes == ["https"])
        precondition(jpg.matches(".jpeg") && jpg.matches("public.jpeg") && !jpg.matches(".pdf"))
        precondition(link.matches("mailto:"))
        let recommended = Recommendation.ranked([jpg.id, pdf.id], using: mock)
        precondition(recommended.count == 2 && recommended[0].supported.count == 2)
        precondition(recommended[1].plan([jpg, pdf]).map(\.id) == [jpg.id])
        let plan = Updates.plan([jpg, jpg, pdf, link], to: new)
        precondition(plan.count == 2 && plan[0].id == jpg.id && plan[1].reverse == nil)
        mock.seed(jpg.id, old)
        let first = await Updates.perform(plan[0], using: mock)
        let second = await Updates.perform(plan[1], using: mock)
        precondition(first == .verified && second == .verified && mock.calls == 2)
        let repeatWrite = await Updates.perform(plan[0], using: mock)
        precondition(repeatWrite == .unchanged && mock.calls == 2)
        let undo = plan[0].reverse!
        mock.seed(jpg.id, third)
        let conflict = await Updates.perform(undo, using: mock)
        precondition(conflict == .conflict && mock.calls == 2)
        mock.seed(jpg.id, new)
        let restored = await Updates.perform(undo, using: mock)
        precondition(restored == .verified && mock.current(jpg.id) == old)
        let missing = await Updates.perform(Updates.plan([jpg], to: mock.unavailable)[0], using: mock)
        precondition(missing == .missing && mock.calls == 3)
        let declined = await Updates.perform(Updates.plan([jpg], to: mock.rejected)[0], using: mock)
        guard case .failed = declined else { fatalError("declined was reported as applied") }
        let unverified = await Updates.perform(Updates.plan([jpg], to: mock.ignored)[0], using: mock)
        precondition(unverified == .unverified && mock.current(jpg.id) == old)
        print("PASS simulated batch, deduplication, alias search, conflict, undo, cancellation and failed verification")

        let domain = "DoyiChecks." + UUID().uuidString
        let prefs = UserDefaults(suiteName: domain)!
        defer { prefs.removePersistentDomain(forName: domain) }
        let model = AssociationModel(service: mock, defaults: prefs)
        func scheme(_ name: String, _ app: URL?) -> Entry {
            Entry(id: .scheme(name), group: .links, title: SchemeCatalog.title(name), tags: [], app: app)
        }
        let pair = [scheme("music", old), scheme("musics", old)]
        let grouped = SchemeCatalog.grouped(pair + [scheme("redis", old), scheme("redis+ssh", old)])
        precondition(grouped.count == 2 && grouped[0].labels == ["music:", "musics:"])
        precondition(grouped[1].members.count == 2)
        precondition(SchemeCatalog.grouped([pair[0], scheme("musics", new)]).count == 2)
        precondition(SchemeCatalog.grouped([scheme("test", nil), scheme("tests", nil)]).count == 2)
        model.choose(grouped, ids: [pair[0].id])
        guard case .choose(let picked) = model.modal else { fatalError("No scheme variants") }
        precondition(picked == pair && Updates.plan(picked, to: new).map(\.id) == pair.map(\.id))
        model.modal = nil
        print("PASS scheme variants, different handlers and unrelated suffixes")
        model.toggleAll(in: [jpg, pdf])
        precondition(model.selection == [jpg.id, pdf.id])
        model.choose([jpg, pdf, link], ids: model.selection)
        guard case .choose(let selected) = model.modal else { fatalError("Missing batch") }
        precondition(selected.map(\.id) == [jpg.id, pdf.id])
        model.modal = nil
        model.toggleAll(in: [jpg, pdf])
        precondition(model.selection.isEmpty)
        model.toggleAll(in: [jpg, link])
        model.query = ".pdf"
        precondition(model.selection.isEmpty)
        model.toggleAll(in: [pdf])
        precondition(model.selection == [pdf.id])
        model.navigate(to: .category(.images))
        precondition(model.selection.isEmpty && model.query.isEmpty)
        print("PASS batch scope, select all, clear all and search/page boundaries")
        model.changes.history.record(plan)
        let again = AssociationModel(service: mock, defaults: prefs)
        precondition(again.history.count == 1 && again.history[0].changes.count == 2)
        precondition(again.history[0].changes[0].reverse?.after == old)
        jpg.app = nil
        precondition(Updates.plan([jpg], to: new)[0].reverse == nil)
        print("PASS persistent history, batch grouping and non-reversible defaults")
    }
}
