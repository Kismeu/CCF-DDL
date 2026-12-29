import AppKit
import Foundation

@main struct Checks {
    @MainActor static func main() throws {
        var passed = 0
        func check(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
            guard try condition() else { fatalError("FAIL: " + message) }
            passed += 1
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CountdownTests-" + UUID().uuidString)
        let suite = "test.ccfcountdown." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        let store = LocalStore(directory: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: dir)
            prefs.removePersistentDomain(forName: suite)
        }
        let seed = try Data(contentsOf: URL(fileURLWithPath: "Resources/seed.json"))
        let feed = try JSONDecoder().decode(CachedFeed.self, from: seed)
        try seed.write(to: store.feedURL)
        try feed.text.write(to: dir.appendingPathComponent("calendar.ics"), atomically: true, encoding: .utf8)
        try ParserChecks.run(fixture: dir.appendingPathComponent("calendar.ics").path)
        let iso = ISO8601DateFormatter()
        let now = iso.date(from: "2026-12-28T07:00:00Z")!
        prefs.set("Asia/Shanghai", forKey: "timezone")
        prefs.set(3, forKey: "homeRange31")
        var focused = ContentLibrary()
        focused.subscriptionAreas = ["AI"]
        try store.write(focused)
        let model = CountdownModel(store: store, defaults: prefs, live: false, now: now)
        try check(model.entries.count == 5, "Five upcoming deadlines from original cache")
        try check(model.months == 3 && model.zoneLabel == "北京时间", "Retains existing preferences")
        try check(ClockZone.string(model.entries[0].date!, in: model.zone, "yyyy-MM-dd HH:mm:ss") == "2027-01-05 19:59:59", "Beijing conversion")
        let event = model.futureEvents[0]
        model.hide(.subscribed(event))
        try check(model.entries.count == 4, "Hide just one event")
        let replacement = ConferenceDeadline(id: UUID().uuidString, conference: event.conference, originalTitle: event.originalTitle, stage: event.stage, date: event.date.addingTimeInterval(3600), originalZone: event.originalZone, url: nil, note: "")
        try check(!model.library.shows(replacement), "Stay hidden on new UID and date")
        model.update { $0.hidden.removeAll(); $0.showAbstracts = false }
        try check(model.entries.count == 3, "Stage filtering")
        model.update { $0.showAbstracts = true }
        var draft = ItemDraft(defaultZone: model.zoneID, now: now)
        try check((try? draft.makeItem(now: now)) == nil, "Empty title rejected")
        draft.title = "  合作论文初稿  "
        draft.note = "  校对公式，整理实验结果。\n"
        draft.link = "example.com/测试"
        draft.date = now.addingTimeInterval(7200)
        try model.save(draft)
        try check(model.entries.first?.title == "合作论文初稿", "Sort and trim personal entries")
        try check(model.entries.first?.url?.scheme == "https", "Website input")
        try check(try store.read() == model.library, "Local JSON round trip")
        let id = model.library.items[0].id
        var edit = ItemDraft(item: model.library.items[0], defaultZone: model.zoneID, now: now)
        edit.title = "实验记录"
        edit.hasDeadline = false
        try model.save(edit)
        try check(model.library.items.count == 1 && model.library.items[0].id == id && model.entries.first?.date == nil, "Edit to persistent note")
        model.update { $0.showFeed = false }
        try check(model.entries.count == 1 && model.entries.first?.title == "实验记录", "Only personal entries")
        let reopened = CountdownModel(store: store, defaults: prefs, live: false, now: now)
        try check(reopened.library == model.library && reopened.entries.count == 1, "Reopen preserves content and display controls")
        reopened.hide(reopened.entries[0])
        try check(reopened.entries.isEmpty, "Hide own entry")
        reopened.update { $0.items[0].visible = true }
        try check(reopened.entries.count == 1, "Restore own entry")
        reopened.delete(reopened.library.items[0])
        try check(try store.read().items.isEmpty, "Deletion persisted")
        draft.date = now.addingTimeInterval(-1)
        try check((try? draft.makeItem(now: now)) == nil, "Reject past deadline")
        draft.date = now.addingTimeInterval(420 * 86_400)
        try reopened.save(draft)
        try check(reopened.months == 0 && reopened.entries.count == 1, "Show newly added distant item")
        let later = CountdownModel(store: store, defaults: prefs, live: false, now: draft.date)
        try check(later.entries.isEmpty && later.library.items.count == 1, "Recover expired items through manager")
        try check(later.months == 0, "All time range persists")
        let aoe = ClockZone.resolve("Etc/GMT+12")
        let aa = ClockZone.keepingWallTime(now, from: model.zone, to: aoe)!
        try check(aa.timeIntervalSince(now) == 20 * 3600, "Keep wall clock when changing input zone")
        let dst = iso.date(from: "2027-03-14T02:30:00Z")!
        try check(ClockZone.keepingWallTime(dst, from: ClockZone.resolve("UTC"), to: ClockZone.resolve(ClockZone.newYork)) == nil, "Reject nonexistent spring DST time")
        for bad in ["file:///etc/hosts", "javascript:alert(1)", "mailto:test@example.org", "https://", "not a website", "https://user:password@host.example", "x:///a"] {
            try check((try? ItemDraft.webURL(bad)) == nil, "Reject non-website input")
        }
        try check(Remaining(until: now.addingTimeInterval(1), now: now).unit == "分钟", "Short countdown")
        try check(Remaining(until: now.addingTimeInterval(3601), now: now).number == "1", "Avoid rounding up by an hour")
        try check(Remaining(until: now.addingTimeInterval(7800), now: now).spoken == "2 小时 10 分钟", "Hour and minute precision")
        try check(Remaining(until: now.addingTimeInterval(59), now: now).spoken == "不到 1 分钟", "Last minute precision")
        try check(Remaining(until: now.addingTimeInterval(86401), now: now).number == "2", "Round partial day up")
        try check(try Data(contentsOf: store.feedURL) == seed, "Personal changes never modify feed")
        let badFile = Data("unreadable".utf8)
        try badFile.write(to: store.contentURL)
        let damaged = CountdownModel(store: store, defaults: prefs, live: false, now: now)
        try check(damaged.storageIssue != nil && !damaged.update { $0.showPapers = false }, "No overwrite after read failure")
        try check(try Data(contentsOf: store.contentURL) == badFile, "Preserve unreadable file")
        print("PASS: \(passed) additional content, persistence, filtering and time checks.")
    }
}
