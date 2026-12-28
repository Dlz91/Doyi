import AppKit
import UniformTypeIdentifiers

extension Checks {
    @MainActor static func checkSystem() async throws {
        let domain = "DoyiChecks." + UUID().uuidString
        let prefs = UserDefaults(suiteName: domain)!
        defer { prefs.removePersistentDomain(forName: domain) }
        let new = URL(fileURLWithPath: "/Fake/C.app")
        let live = AssociationModel(service: DefaultAppService(), defaults: prefs)
        live.loadInitial()
        while live.loading { try await Task.sleep(for: .milliseconds(10)) }
        let favorites = live.visible.map(\.id)
        precondition(!favorites.isEmpty && live.rows.count < 100)
        let start = ContinuousClock.now
        live.query = "mailto:"
        while live.loading { try await Task.sleep(for: .milliseconds(10)) }
        precondition(live.visible.contains { $0.id == .scheme("mailto") })
        live.query = ""
        precondition(live.visible.map(\.id) == favorites)
        print("PASS lazy favorites, on-demand search and return to the same favorites")
        while live.loading { try await Task.sleep(for: .milliseconds(10)) }
        print("Read-only index:", live.rows.count, "types,", live.groups.count, "apps in", start.duration(to: .now))
        precondition(live.rows.count == Set(live.rows.map(\.id)).count)
        precondition(live.visible.contains { $0.id == .type("public.jpeg") })
        live.query = ".jpg"
        precondition(live.visible.contains { $0.tags.contains("jpeg") })
        live.query = ".ts"
        let matches = live.visible.filter { $0.tags.contains("ts") }
        precondition(!matches.isEmpty && (matches.count == 1 || matches.allSatisfy(\.ambiguous)))
        live.query = "mailto:"
        precondition(live.visible.contains { $0.id == .scheme("mailto") })
        _ = NSApplication.shared
        live.query = ""
        live.query = ".jpg"
        precondition(live.favoriteEntries.map(\.id) == favorites)
        live.query = ""
        let table = AssociationTable(model: live)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        scroll.documentView = table
        let visible = live.visible
        table.update(entries: visible, selection: [])
        scroll.layoutSubtreeIfNeeded()
        func click(_ row: Int) {
            let view = table.view(atColumn: 0, row: row, makeIfNecessary: true) as! CheckCell
            view.button.performClick(nil)
        }
        click(0)
        click(2)
        let header = table.headerView!.subviews.compactMap { $0 as? NSButton }.first!
        precondition(live.selection == [visible[0].id, visible[2].id] && header.state == .mixed)
        let handler = table.view(atColumn: 3, row: 0, makeIfNecessary: true) as! HandlerCell
        handler.button.performClick(nil)
        guard case .choose(let chosen) = live.modal else { fatalError("No app chooser") }
        precondition(chosen.count == 2)
        live.modal = nil
        table.sortDescriptors = [NSSortDescriptor(key: "title", ascending: false)]
        precondition(live.selection == [visible[0].id, visible[2].id])
        header.performClick(nil)
        precondition(live.selection == Set(visible.map(\.id)) && header.state == .on)
        header.performClick(nil)
        precondition(live.selection.isEmpty && header.state == .off)
        live.query = ".jpg"
        table.update(entries: live.visible, selection: [])
        table.selectAll(nil)
        precondition(!live.selection.isEmpty && live.selection == Set(live.visible.map(\.id)))
        live.query = ""
        live.navigate(to: .files)
        table.update(entries: live.visible, selection: [])
        header.performClick(nil)
        precondition(live.selection == Set(live.visible.map(\.id)))
        print("PASS AppKit row clicks, batch picker, sorting, mixed checkbox and full list", live.selection.count)

        // The icon and the text must both be present, including on a reused row.
        let ssh = Entry(id: .scheme("ssh"), group: .links, title: "SSH", tags: [])
        func titleStartsAfterIcon() -> Bool {
            table.update(entries: [ssh], selection: [])
            let cell = table.view(atColumn: 1, row: 0, makeIfNecessary: true) as! TitleCell
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 80, pixelsHigh: 54,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            cell.draw(cell.bounds)
            NSGraphicsContext.restoreGraphicsState()
            func hasInk(_ range: Range<Int>) -> Bool {
                range.contains { x in (0..<54).contains { bitmap.colorAt(x: x, y: $0)!.alphaComponent > 0.5 } }
            }
            precondition(hasInk(0..<32))
            return hasInk(43..<80)
        }
        live.navigate(to: .category(.links))
        precondition(titleStartsAfterIcon() && table.tableColumns[2].title == L10n.text("Scheme"))
        live.query = "ssh:"
        precondition(titleStartsAfterIcon() && table.tableColumns[1].title == L10n.text("File Type"))
        live.query = ""
        precondition(titleStartsAfterIcon())
        let groups = live.visible
        let schemes = live.rows.filter { $0.group == .links }
        let allMembers = groups.flatMap(\.members)
        precondition(allMembers.count == schemes.count && Set(allMembers.map(\.id)) == Set(schemes.map(\.id)))
        precondition(groups.allSatisfy { group in group.members.allSatisfy { $0.app == group.app } })
        table.sortDescriptors = []
        table.update(entries: groups, selection: [])
        if let index = groups.firstIndex(where: { !$0.variants.isEmpty }) {
            let handler = table.view(atColumn: 3, row: index, makeIfNecessary: true) as! HandlerCell
            handler.button.performClick(nil)
            guard case .choose(let members) = live.modal else { fatalError("Missing scheme group") }
            precondition(members == groups[index].members)
            live.modal = nil
        }
        header.performClick(nil)
        live.choose(groups, ids: live.selection)
        guard case .choose(let batch) = live.modal else { fatalError("Missing scheme batch") }
        precondition(batch == allMembers)
        live.modal = nil
        print("PASS colored rows, group picker and select all:", groups.count, "groups,", batch.count, "protocols")
        let web = live.rows.first { $0.id == .scheme("https") }!
        live.selection = [web.id]
        live.updateApplications([web.id: new])
        let split = live.visible.filter { live.selection.contains($0.id) }.flatMap(\.members)
        precondition(Set(split.map(\.id)) == Set(groups.first { $0.id == web.id }!.members.map(\.id)))
        live.query = "https:"
        precondition(live.visible.contains { $0.id == web.id && $0.variants.isEmpty })
        live.query = ""
        live.navigate(to: .files)
        table.update(entries: live.visible, selection: [])
        let real = DefaultAppService()
        precondition(!real.candidates(.type("public.jpeg")).isEmpty)
        precondition(real.current(.scheme("https")) != nil)
        let sample = URL(fileURLWithPath: "Tools/Apricot.png")
        precondition(FileInfo(url: sample, service: real)?.entry.id == .type("public.png"))
        print("PASS live UTType, URL scheme, app candidates, file inspection and search")

        let firstApp = visible.compactMap(\.app).first!
        let icon = AppArtwork.icon(firstApp)
        precondition(icon === AppArtwork.icon(firstApp))
        let bitmap = icon.representations.first as! NSBitmapImageRep
        precondition(bitmap.pixelsWide == 64 && bitmap.pixelsHigh == 64)
        precondition(bitmap.colorAt(x: 32, y: 32)!.alphaComponent > 0)
        print("PASS live default application icon and thumbnail reuse")

    }
}
