import Foundation
import AppKit

@main struct CatalogChecks {
    @MainActor static func main() throws {
        var passed = 0
        func expect(_ ok: @autoclosure () throws -> Bool, _ what: String) throws {
            guard try ok() else { fatalError("FAIL: " + what) }
            passed += 1
        }
        let suite = "test.ccfdelta." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(3, forKey: "months")
        defaults.set(ClockZone.beijing, forKey: "timezone")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ccfdelta-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = LocalStore(directory: folder)
        defer {
            try? FileManager.default.removeItem(at: folder)
            defaults.removePersistentDomain(forName: suite)
        }
        let iso = ISO8601DateFormatter()
        let now = iso.date(from: "2026-12-28T08:30:00Z")!
        let legacy = Data(#"{"version":1,"items":[],"showFeed":true,"showAbstracts":true,"showPapers":true,"hidden":[]}"#.utf8)
        try legacy.write(to: store.oldContentURL)
        let model = CountdownModel(store: store, defaults: defaults, live: false, now: now)
        let db = model.catalog
        try expect(model.storageIssue == nil && model.library.selected.isEmpty, "v2 files open without a migration error")
        try expect(db.sourceCount == 391 && db.venues.count == 732 && db.byID.count == 732, "391 live conference series plus official-only listings")
        try expect(db.venues.filter { $0.info.journal }.count == 291, "295 subject entries deduplicated to 291 journals")
        try expect(db.deadlines.values.filter { $0.date > now }.count == 185, "all published future abstract and paper timestamps")
        try expect(db.automatic.count == 103 && model.futureEvents.count == 5, "original AI subscription intact")
        try expect(db.venues.filter { $0.info.journal }.allSatisfy { $0.milestones.isEmpty }, "no synthetic journal dates")
        let all = db.venues.filter { !$0.info.journal }
        try expect(all.count == 441 && Set(all.map(\.id)).count == 441, "unique conference identities")
        try expect(Set(db.venues.flatMap { $0.info.areas }) == Set(Area.ordered), "all 10 subjects")
        try expect(db.deadlines.count == 4196, "all parseable non-TBD dates in reference feed")
        let doc = try JSONDecoder().decode(CachedFeed.self, from: Data(contentsOf: storeFixture("seed")))
        let prior = try DeadlineParser.parse(doc.text).filter { $0.date > now }
        try expect(Set(prior.map(\.displayKey)) == Set(model.futureEvents.map(\.displayKey)), "legacy hidden keys compatible")
        try expect(Set(prior.map(\.date)) == Set(model.futureEvents.map(\.date)), "old and new deadline feeds agree")
        func search(_ words: String, tab: AddTab = .conference, rank: String = "", area: String = "", scope: CatalogScope = .any, selected: Set<String> = []) -> [CatalogResult] {
            CatalogSearch(tab: tab, query: words, rank: rank, area: area, scope: scope).results(db, now: now, selected: selected)
        }
        try expect(search("FSE").prefix(2).map { $0.venue.info.areas[0] }.sorted() == ["SC","SE"], "disambiguate same short names")
        try expect(search("IJCAI 2027").first?.dates.count == 2 && search("IJCAI 2027").first?.venue.info.rank == "B", "current CCF grade, two stages")
        try expect(search("IcMl2027").first?.venue.info.title == "ICML", "case-insensitive abbreviation with attached year")
        try expect(search("ACM MM").first?.venue.info.title == "ACM MM", "multi-word abbreviation")
        try expect(search("NIPS").first?.venue.info.title == "NeurIPS", "former name")
        try expect(search("KDD").first?.venue.info.title == "SIGKDD", "popular abbreviation")
        try expect(search("计算机视觉").contains { $0.venue.info.title == "CVPR" }, "Chinese alias")
        try expect(search("International Joint Conference on Artificial Intelligence").first?.venue.id == "AI/ijcai", "full name")
        try expect(search("T-PAMI", tab: .journal).first?.venue.info.title == "TPAMI", "hyphens ignored")
        try expect(search("PAMI", tab: .journal).first?.venue.info.title == "TPAMI", "journal alias")
        try expect(search("machine learning research", tab: .journal).first?.venue.info.title == "JMLR", "journal long name search")
        try expect(search("模式分析与机器智能", tab: .journal).first?.venue.info.title == "TPAMI", "journal Chinese alias")
        try expect(search("", tab: .journal, rank: "A", area: "AI").map { $0.venue.info.title } == ["AI","IJCV","JMLR","TPAMI"], "AI A journals")
        try expect(search("DKE", tab: .journal, area: "DB").first?.id == search("DKE", tab: .journal, area: "AI").first?.id, "same journal covers two subjects")
        try expect(search("FSE", area:"SE").first?.id == "SE/fse", "filter by area")
        try expect(search("", rank:"A", area:"AI", scope:.scheduled).count == 3, "grade plus area plus date filter")
        try expect(search("", scope:.scheduled).count == 111, "upcoming filter")
        try expect(search("", scope:.pending).count == 330, "pending filter")
        try expect(search("CVPR", scope:.scheduled).isEmpty, "expired submission and future rebuttal are not a new deadline")
        try expect(search("NonexistentTestVenue8675309").isEmpty, "empty result")
        let round = search("SIGMOD 2028").first!
        try expect(round.dates.count == 8 && round.dates.last?.round == "第 4 轮", "all SIGMOD rounds")
        try expect(search("VLDB 2027").first?.dates.first?.priorAbstract.map { $0 < now } == true, "registered abstract requirement shown")
        let session = AddSession(tab: .conference, zone: model.zoneID, now: now)
        session.filter.query = "ICML"
        session.setTab(.journal)
        session.filter.query = "TPAMI"
        session.setTab(.conference)
        try expect(session.filter.query == "ICML", "per-tab search state")
        let target = search("IJCAI").first!
        let abstract = CatalogSelection(venue: target.venue, event: target.dates[0])
        let paper = CatalogSelection(venue: target.venue, event: target.dates[1])
        try expect(model.add(abstract) && model.add(abstract) && model.picks.count == 1, "repeat add is idempotent")
        try expect(model.entries.count == 6 && model.entries.contains { $0.id == "catalog-" + abstract.id }, "new selection on home")
        try expect(model.add(paper) && model.entries.count == 7, "full paper and abstract independent")
        try expect(model.remove(abstract) && model.entries.count == 6 && model.selectedIDs.contains(paper.id), "remove only chosen stage")
        try expect(try Data(contentsOf: store.oldContentURL) == legacy, "do not overwrite v2 file")
        let repeatModel = CountdownModel(store: store, defaults: defaults, live: false, now: now)
        try expect(repeatModel.selectedIDs == model.selectedIDs && !repeatModel.selectedIDs.contains(abstract.id), "relaunch preserves removal")
        try expect(search("IJCAI",scope:.saved,selected:model.selectedIDs).first?.dates.map(\.id) == [paper.id], "saved-only milestones")
        try expect(search("IJCAI",scope:.available,selected:model.selectedIDs).first?.dates.map(\.id) == [abstract.id], "available-only milestones")
        let old = model.futureEvents[0]
        let auto = CatalogSelection(venue: db.byID[old.seriesID!]!, event: old)
        try expect(model.add(auto) && model.entries.count == 6 && model.picks.count == 1, "avoid duplicate auto feed")
        try expect(model.remove(auto) && !model.selectedIDs.contains(old.id) && model.entries.count == 5, "remove default without disabling feed")
        let removed = CountdownModel(store: store, defaults: defaults, live: false, now: now)
        try expect(!removed.selectedIDs.contains(old.id), "default deletion persists")
        try expect(model.add(auto) && model.entries.count == 6, "restore automatic item")
        model.update { $0.showFeed = false }
        try expect(model.entries.count == 1 && model.library.needsCalendar, "manually picked deadlines survive disabling default feed")
        try expect(model.add(auto) && model.entries.count == 2, "add former default while auto disabled")
        model.update { $0.showFeed = true }
        try expect(model.entries.count == 6 && Set(model.entries.map(\.id)).count == 6, "auto re-enable cannot duplicate manual choice")
        try expect(model.remove(auto) && !model.selectedIDs.contains(old.id), "manual and automatic duplicate removed together")
        let far = CatalogSelection(venue: round.venue, event: round.dates.last!)
        try expect(model.add(far) && model.months == 0 && model.entries.contains { $0.date == far.event?.date }, "far deadline visible immediately")
        let jr = search("TPAMI",tab:.journal).first!.venue
        let journal = CatalogSelection(venue: jr, event: nil)
        try expect(model.add(journal) && model.entries.contains { $0.title == "TPAMI" && $0.date == nil && $0.badge == "期刊" }, "journal on home without fabricated date")
        let journalPick = model.library.selected.first { $0.id == jr.id }!
        let goal = now.addingTimeInterval(2*86400)
        try model.setGoal(for:journalPick, date:goal, zoneID:ClockZone.beijing)
        try expect(model.entries.first?.date == goal && model.entries.first?.badge == "个人目标", "journal target labeled and sorted")
        let restored = CountdownModel(store: store, defaults: defaults, live:false, now:now)
        try expect(restored.picks.first { $0.info.journal }?.date == goal, "journal target persists")
        let expired = CountdownModel(store: store, defaults: defaults, live:false, now:goal.addingTimeInterval(10))
        try expect(expired.picks.first { $0.info.journal }?.badge == "目标已到期", "journal remains when personal target passes")
        try model.setGoal(for:journalPick, date:nil, zoneID:ClockZone.beijing)
        try expect(model.picks.first { $0.info.journal }?.date == nil && model.selectedIDs.contains(jr.id), "clear date without deleting journal")
        try expect(model.remove(journal) && !model.selectedIDs.contains(jr.id), "delete journal")
        let cvpr = search("CVPR").first!.venue
        let watch = CatalogSelection(venue: cvpr, event: nil)
        try expect(model.add(watch) && model.entries.contains { $0.title == "CVPR" && $0.badge == "待公布" }, "watch without a deadline")
        let watcher = model.library.selected.first { $0.id == cvpr.id }!
        var published = target.dates[0]
        published.seriesID = cvpr.id
        let newVenue = Venue(cvpr.info, milestones:[published])
        let refreshed = CatalogIndex(venues:[newVenue],sourceCount:1)
        try expect(watcher.resolve(in:refreshed, at:now).date == published.date, "followed conference acquires next live date")
        try expect(model.remove(watch) && !model.selectedIDs.contains(watch.id), "remove pending venue")
        let chosen = CatalogPick(venue:target.venue,event:paper.event)
        let shifted = ConferenceDeadline(id:paper.id,conference:"IJCAI 2027",originalTitle:"IJCAI 2027 Deadline",stage:.paper,date:paper.event!.date.addingTimeInterval(86400),originalZone:"AoE",url:nil,note:"",seriesID:target.id,editionYear:2027)
        let updated = CatalogIndex(venues:[Venue(target.venue.info,milestones:[shifted])],sourceCount:1)
        try expect(chosen.resolve(in:updated,at:now).date == shifted.date, "date changed upstream while retaining saved identity")
        let missing = CatalogIndex(venues:[Venue(target.venue.info)],sourceCount:1)
        try expect(chosen.resolve(in:missing,at:now).badge == "日期待确认", "withdrawn date not presented as current")
        for r in model.picks { model.removePick(r) }
        try expect(model.library.selected.isEmpty, "remove remaining selections")
        let calendar = ClockZone.calendar(ClockZone.resolve("UTC"))
        for wrong in ["TBD","2027-02-29 00:00:00","2027-04-31 23:59:59","2027-01-01 24:00:00","2027-02-01 12:99:00"] {
            try expect(CatalogIndex.parseDate(wrong,using:calendar) == nil,"reject invalid dates")
        }
        try expect((try? CatalogIndex.decode(Data("[]".utf8))) == nil,"reject empty update")
        try expect((try? CatalogIndex.decode(Data("<html>error</html>".utf8))) == nil,"reject invalid update")
        try expect(CatalogIndex.checkedLink("file:///tmp/file") == nil, "discard invalid external link")
        print("PASS: \(passed) catalog, search, filters, selections, removal, relaunch and update checks.")
    }
    static func storeFixture(_ name:String) -> URL { URL(fileURLWithPath: "Resources/" + name + ".json") }
}
