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
        try expect(model.months == 3 && model.library.activeAreas == ["AI"], "pre-upgrade three-month AI dashboard restored")
        try expect(model.entries.count == 5 && model.entries.allSatisfy { $0.date != nil && $0.seriesID?.hasPrefix("AI/") == true }, "only upcoming AI deadlines selected by default")
        try expect(model.followedConferences.count == 7 && db.aVenues.count == 58, "full A directory remains available without subscribing to all of it")
        try expect(!FileManager.default.fileExists(atPath: store.contentURL.path), "migration leaves library untouched on launch")
        try expect(ContentLibrary().activeAreas == ["AI"], "new libraries have a small default")
        var invalid = ContentLibrary()
        invalid.subscriptionAreas = ["unknown"]
        try expect(invalid.activeAreas == ["AI"], "unknown directions fail back to AI")
        defaults.removeObject(forKey: "months")
        let fresh = CountdownModel(store: store, defaults: defaults, live: false, now: now)
        try expect(fresh.months == 3 && fresh.entries.count == 5, "new user defaults to the next three months")
        defaults.set(6, forKey: "months")
        let oldRange = CountdownModel(store: store, defaults: defaults, live: false, now: now)
        try expect(oldRange.months == 6, "a saved pre-upgrade half-year view remains valid")
        defaults.set(0, forKey: "homeRange31")
        let latestRange = CountdownModel(store: store, defaults: defaults, live: false, now: now)
        try expect(latestRange.months == 0 && latestRange.library.activeAreas == ["AI"] && latestRange.entries.count == 9, "explicit all-dates choice does not opt into all subjects")
        defaults.set(99, forKey: "homeRange31")
        let invalidRange = CountdownModel(store: store, defaults: defaults, live: false, now: now)
        try expect(invalidRange.months == 6, "invalid newer preference falls back to the saved older one")
        defaults.removeObject(forKey: "homeRange31")
        defaults.set(3, forKey: "months")
        model.setSubscriptionAreas(Set(Area.ordered))
        model.months = 0
        let explicitAll = CountdownModel(store: store, defaults: defaults, live: false, now: now)
        try expect(explicitAll.followedConferences.count == 58 && explicitAll.months == 0, "all areas and all dates still work by explicit opt-in")
        try expect(model.followedConferences.count == 58 && db.aVenues.count == 58, "all 58 CCF A conference series available")
        let initial = model.entries
        let activeSeries = Set(initial.compactMap(\.seriesID))
        try expect(activeSeries == Set(db.aVenues.map(\.id)), "every A series has an on-home date or pending card")
        try expect(initial.filter({ $0.date != nil }).count == 50 && initial.filter({ $0.date == nil }).count == 36, "dated milestones followed by 36 pending conferences")
        try expect(initial.compactMap(\.date) == initial.compactMap(\.date).sorted(), "homepage deadlines are in chronological order")
        try expect(initial.suffix(36).allSatisfy { $0.badge == "待公布" }, "no fabricated dates for the pending section")
        try expect(Set(initial.map(\.id)).count == initial.count, "no duplicate entries after default subscription change")
        try expect(!initial.contains { $0.seriesID == "SC/fse" } && initial.contains { $0.seriesID == "SE/fse" }, "do not subscribe to unrelated namesakes")
        let sevenDays: TimeInterval = 7 * 24 * 3600
        try expect(!UpdateSchedule.due(at: now.addingTimeInterval(sevenDays-1), lastSuccess:now, lastAttempt:nil, bundledOnly:false), "no auto refresh one second before seven days")
        try expect(UpdateSchedule.due(at: now.addingTimeInterval(sevenDays), lastSuccess:now,lastAttempt:nil,bundledOnly:false), "due at seven full days")
        try expect(UpdateSchedule.due(at: now.addingTimeInterval(8*86400),lastSuccess:now,lastAttempt:nil,bundledOnly:false), "catch up after being offline")
        try expect(UpdateSchedule.due(at:now,lastSuccess:nil,lastAttempt:nil,bundledOnly:true), "initial launch fetches dates")
        try expect(!UpdateSchedule.due(at:now,lastSuccess:nil,lastAttempt:now.addingTimeInterval(-1800),bundledOnly:true), "do not retry a failed update on every tick")
        try expect(UpdateSchedule.due(at:now,lastSuccess:nil,lastAttempt:now.addingTimeInterval(-3600),bundledOnly:true), "hourly retry on failed update")
        let ml = db.byID["AI/icml"]!
        try expect(model.stopTracking(ml), "unsubscribe conference")
        try expect(model.followedConferences.count == 57 && !model.entries.contains { $0.seriesID == ml.id }, "all stages disappear on unsubscribe")
        try expect(!model.selectedIDs.contains(where: { $0.hasPrefix("AI/icml|") }), "all stages are deselected")
        let inactive = CountdownModel(store:store,defaults:defaults,live:false,now:now)
        try expect(inactive.library.stopped(ml.id) && !inactive.entries.contains { $0.seriesID == ml.id }, "unsubscription saved to disk")
        inactive.setSubscriptionAreas(["DB"])
        inactive.setSubscriptionAreas(Set(Area.ordered))
        inactive.update { $0.showFeed = false }
        inactive.update { $0.showFeed = true; $0.hidden.removeAll() }
        try expect(!inactive.entries.contains { $0.seriesID == ml.id }, "area, feed or hidden-stage reset cannot resubscribe muted series")
        let fixture = try Data(contentsOf:storeFixture("allconf"))
        var generated = try JSONSerialization.jsonObject(with:fixture) as! [[String:Any]]
        let index = generated.firstIndex { $0["conference_key"] as? String == ml.id }!
        var editions = generated[index]["confs"] as! [[String:Any]]
        var replacement = editions.last!
        replacement["timeline"] = [["deadline": "2027-03-23 23:59:59"]]
        editions[editions.count-1] = replacement
        replacement["year"] = 2028
        replacement["id"] = "icml28"
        replacement["timeline"] = [["deadline":"2028-01-21 23:59:59"]]
        editions.append(replacement)
        generated[index]["confs"] = editions
        try JSONSerialization.data(withJSONObject:generated).write(to:store.catalogURL)
        let afterChange = CountdownModel(store:store,defaults:defaults,live:false,now:now)
        try expect(afterChange.catalog.byID[ml.id]!.upcoming(now).count == 2, "postponed deadline and next edition in refreshed catalog")
        try expect(!afterChange.futureEvents.contains { $0.seriesID == ml.id } && !afterChange.entries.contains { $0.seriesID == ml.id }, "postponement and new edition cannot restore a deleted conference")
        try expect(afterChange.resumeTracking(ml) && afterChange.entries.filter { $0.seriesID == ml.id }.count == 2, "manual restore follows the revised schedule")
        try FileManager.default.removeItem(at:store.catalogURL)
        try expect(model.resumeTracking(ml), "restore subscription on the baseline model")
        let pending = db.byID["AI/cvpr"]!
        try expect(model.selectedIDs.contains(pending.id), "default watch covers pending A venues")
        try expect(model.remove(CatalogSelection(venue:pending,event:nil)) && model.library.stopped(pending.id), "remove undated conference stops the whole series")
        try expect(model.resumeTracking(pending) && model.entries.contains { $0.seriesID == pending.id }, "resume undated watch")
        let one = ml.upcoming(now).first!
        model.hide(.subscribed(one))
        try expect(!model.library.stopped(ml.id) && model.entries.filter { $0.seriesID == ml.id }.count == 1, "single-stage removal preserves other stages")
        model.setAutomatic(one,true)
        model.months = 3
        try expect(!model.entries.contains { $0.date == nil } && !model.entries.contains { $0.date ?? now > now.addingTimeInterval(100 * 86400) }, "three month filter suppresses auto pending and distant items")
        model.setSubscriptionAreas(["AI"])
        try expect(db.automatic(in: ["AI"]).count == 103 && model.futureEvents.count == 5, "original AI subscription intact")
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
            CatalogSearch(tab: tab, query: words, ranks: rank.isEmpty ? [] : [rank], areas: area.isEmpty ? [] : [area], scope: scope).results(db, now: now, selected: selected)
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
        let rankMix = CatalogSearch(ranks: ["A","B"], areas: ["AI","DB"]).results(db,now:now,selected:[])
        try expect(Set(rankMix.map { $0.venue.info.rank }) == ["A","B"] && rankMix.allSatisfy { !Set($0.venue.info.areas).isDisjoint(with:["AI","DB"]) }, "multiple checked ranks AND multiple directions")
        let multi = CatalogSearch(areas: ["DB", "AI"])
        let combined = multi.results(db, now: now, selected: [])
        let union = Set(search("",area:"AI").map(\.id) + search("",area:"DB").map(\.id))
        try expect(Set(combined.map(\.id)) == union && combined.count == union.count, "multi-select returns the union without duplicates")
        let scheduled = CatalogSearch(ranks: ["A"], areas: ["AI","DB","CG"], scope: .scheduled).results(db, now: now, selected: [])
        try expect(scheduled.allSatisfy { $0.venue.info.rank == "A" && !$0.dates.isEmpty && !Set($0.venue.info.areas).isDisjoint(with: ["AI","DB","CG"]) }, "compound rank, status, and area filters")
        try expect(scheduled.contains { $0.id == "AI/icml" } && scheduled.contains { $0.id == "DB/sigmod" }, "dates from two disciplines included")
        let journals = CatalogSearch(tab: .journal, query: "DKE", areas: ["AI", "DB"]).results(db, now: now, selected: [])
        try expect(journals.filter { $0.venue.info.title == "DKE" }.count == 1, "single copy of a journal matching multiple selected areas")
        let everything = CatalogSearch(areas: Set(Area.ordered)).results(db, now: now, selected: [])
        try expect(everything.map(\.id) == search("").map(\.id), "all subjects equal unrestricted results in the same order")
        try expect(Area.summary(["DB","AI"]) == "AI + DB", "stable filter summary")
        try expect(Area.summary([]) == "全部方向" && Area.summary(Set(Area.ordered)) == "全部方向", "unrestricted labels")
        try expect(Area.description(["DB", "AI"]) == "人工智能、数据库与检索", "readable direction names")
        model.openAdd()
        model.adding?.chooseAreas(["DB", "AI", "UNKNOWN"])
        model.adding?.chooseRanks(["A","C","N","UNKNOWN"])
        model.adding?.setTab(.journal)
        try expect(model.adding?.filter.areas.isEmpty == true, "journal choices start independent of conference choices")
        model.adding?.chooseAreas(["HI","CG"])
        model.adding?.chooseRanks(["A","B","N"])
        try expect(model.adding?.filter.ranks == ["A","B"], "journal filter ignores the unranked category")
        model.adding?.setTab(.conference)
        try expect(model.adding?.filter.areas == ["AI","DB"], "return to selected areas and discard invalid codes")
        model.finishAdding()
        let reloaded = CountdownModel(store: store, defaults: defaults, live:false, now:now)
        reloaded.openAdd(.journal)
        try expect(reloaded.adding?.filter.areas == ["HI","CG"], "journal areas persist across relaunch")
        reloaded.adding?.setTab(.conference)
        try expect(reloaded.adding?.filter.areas == ["AI","DB"], "conference areas persist across relaunch")
        try expect(reloaded.adding?.filter.ranks == ["A","C","N"], "rank filters persist independently")
        reloaded.finishAdding()
        reloaded.browseVenue("AI/icml", fallback: "ICML")
        try expect(reloaded.adding?.filter.areas == ["AI"], "deep link narrows search temporarily")
        reloaded.finishAdding()
        reloaded.openAdd()
        try expect(reloaded.adding?.filter.areas == ["AI","DB"], "deep link did not overwrite saved filters")
        reloaded.adding?.reset()
        reloaded.finishAdding()
        reloaded.openAdd()
        try expect(reloaded.adding?.filter.areas.isEmpty == true && reloaded.adding?.filter.ranks.isEmpty == true, "reset persisted")
        reloaded.finishAdding()
        try expect(model.library.activeAreas == ["AI"], "explicit AI-only subscription respects prior active stages")
        let baseline = model.entries.map(\.id)
        model.setSubscriptionAreas(["AI","DB"])
        try expect(model.entries.count > baseline.count && model.entries.contains { $0.title.hasPrefix("VLDB") }, "CCF A subscription supports multiple research areas")
        let subscribedIDs = model.selectedIDs
        try expect(subscribedIDs.contains(where: { $0.hasPrefix("DB/sigmod") }) && subscribedIDs.contains(where: { $0.hasPrefix("AI/icml") }), "auto-subscription applies across selected directions")
        try expect(!subscribedIDs.contains(where: { $0.hasPrefix("AI/ijcai") }), "a B conference never joins A subscription")
        try expect(try store.read().activeAreas == ["AI","DB"], "subscription areas persisted")
        model.setSubscriptionAreas([])
        try expect(model.library.activeAreas == ["AI","DB"], "cannot accidentally select an empty subscription")
        model.setSubscriptionAreas(["AI"])
        try expect(model.entries.map(\.id) == baseline, "restoring original topics returns the original dashboard")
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
        try expect(model.stopTracking(cvpr) && !model.selectedIDs.contains(cvpr.id), "unsubscribe default pending before choosing it individually")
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
