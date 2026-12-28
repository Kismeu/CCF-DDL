import Foundation
import AppKit

@main struct FeedChecks {
    @MainActor static func main() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CountdownFeed-" + UUID().uuidString)
        let suite = "test.ccfcountdown." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        let store = LocalStore(directory: dir)
        defer {
            try? FileManager.default.removeItem(at: dir)
            prefs.removePersistentDomain(forName: suite)
        }
        var content = ContentLibrary()
        content.showFeed = false
        var draft = ItemDraft(defaultZone: ClockZone.beijing)
        draft.title = "本地测试"
        draft.hasDeadline = false
        content.put(try draft.makeItem())
        try store.write(content)
        let seed = try Data(contentsOf: URL(fileURLWithPath: "Resources/seed.json"))
        try seed.write(to: store.feedURL)
        let model = CountdownModel(store: store, defaults: prefs)
        defer { model.stop() }
        precondition(!model.loading && model.entries.count == 1)
        let before = model.futureEvents
        let choice = model.catalog.venues.first { venue in
            !venue.info.journal && !venue.info.areas.contains("AI") && venue.milestones.contains(where: { $0.date > model.now })
        }!
        let testEvent = choice.upcoming(model.now).first!
        let journal = model.catalog.venues.first { $0.info.title == "TPAMI" }!
        precondition(model.add(CatalogSelection(venue: journal, event: nil)))
        precondition(!model.loading)
        if let first = before.first { model.hide(.subscribed(first)) }
        precondition(model.add(CatalogSelection(venue: choice, event: testEvent)))
        model.update { $0.showFeed = true }
        model.refresh()
        for _ in 0..<340 {
            if !model.loading { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        precondition(!model.loading)
        let stored = try store.read()
        precondition(stored.items == content.items && model.entries.first?.title == "本地测试")
        precondition(stored.selected.count == 2 && model.entries.contains(where: { $0.title == "TPAMI" }))
        precondition(model.picks.contains(where: { $0.id == testEvent.id }))
        if let first = before.first { precondition(!model.library.shows(first)) }
        let after = try Data(contentsOf: store.feedURL)
        precondition(seed == after)
        if let issue = model.feedIssue {
            print("Offline: " + issue)
            precondition(before.count == model.futureEvents.count)
            print("PASS: offline fallback retained subscription, choices and personal items.")
        } else {
            let data = try Data(contentsOf: store.catalogURL)
            let fresh = try CatalogIndex.decode(data)
            precondition(fresh.sourceCount == model.catalog.sourceCount && !fresh.deadlines.isEmpty)
            let relaunch = CountdownModel(store: store, defaults: prefs, live: false)
            precondition(relaunch.lastUpdated != nil && !relaunch.seedOnly && relaunch.picks.count == 2)
            precondition(relaunch.selectedIDs == model.selectedIDs)
            print("PASS: live CCFDDL refresh. \(fresh.sourceCount) series and \(fresh.deadlines.values.filter { $0.date > model.now }.count) upcoming deadlines. Persisted choices reloaded from cache.")
        }
        try Data("corrupt download".utf8).write(to: store.catalogURL)
        let fallback = CountdownModel(store: store, defaults: prefs, live: false)
        precondition(fallback.seedOnly && fallback.catalog.sourceCount > 300 && fallback.picks.count == 2)
        print("PASS: corrupt catalog cache falls back to bundled directory with selections and journal intact.")
    }
}
