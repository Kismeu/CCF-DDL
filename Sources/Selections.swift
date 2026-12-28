import Foundation

/// An explicit choice stores a venue / edition / round / stage identity. The original
/// snapshot lets the app distinguish a removed entry from a later date correction.
struct CatalogPick: Codable, Equatable, Identifiable {
    var info: VenueInfo
    var original: ConferenceDeadline?
    var goal: Date?
    var goalZone: String?
    var id: String { original?.id ?? info.id }

    init(venue: Venue, event: ConferenceDeadline? = nil) {
        info = venue.info
        info.aliases = []
        original = event
    }

    func resolve(in catalog: CatalogIndex, at now: Date) -> ResolvedPick {
        let venue = catalog.byID[info.id]
        let current = venue?.info ?? info
        if let original {
            let event = catalog.deadlines[original.id]
            let candidates = (venue?.milestones ?? []).filter {
                $0.editionYear == original.editionYear && $0.stage == original.stage
            }
            // If the provider inserts/reorders a round, prefer the matching date,
            // then the uniquely named round, before using the saved index.
            let sameDate = candidates.filter { $0.date == original.date }
            let named = candidates.filter { !original.note.isEmpty && $0.note == original.note }
            var matched = event
            if sameDate.count == 1 && event?.date != original.date { matched = sameDate[0] }
            else if named.count == 1 && event?.note != original.note { matched = named[0] }
            else if event == nil && candidates.count == 1 && original.roundName == nil { matched = candidates[0] }
            if catalog.sourceCount == 0 { matched = original }
            return ResolvedPick(saved: self, info: current, event: matched, now: now)
        }
        let next = info.journal ? nil : venue?.milestones.first { $0.date > now }
        return ResolvedPick(saved: self, info: current, event: next, now: now)
    }
}

struct ResolvedPick: Identifiable {
    let saved: CatalogPick
    let info: VenueInfo
    let event: ConferenceDeadline?
    let now: Date
    var id: String { saved.id }
    var title: String { event?.conference ?? saved.original?.conference ?? info.title }
    var date: Date? {
        if let event { return event.date }
        if info.journal, let goal = saved.goal, goal > now { return goal }
        return nil
    }
    var expired: Bool {
        guard let original = saved.original else { return false }
        return (event?.date ?? original.date) <= now
    }
    var badge: String {
        if let event { return event.shortStage }
        if info.journal {
            if let goal = saved.goal { return goal <= now ? "目标已到期" : "个人目标" }
            return "期刊"
        }
        return saved.original == nil ? "待公布" : "日期待确认"
    }
    var subtitle: String {
        if let event { return event.round ?? "" }
        if info.journal && date != nil { return "" }
        if saved.original != nil { return "最新目录未列出这项截止时间" }
        return info.grade + " · " + info.areaLabel
    }
}

extension ContentLibrary {
    var selected: [CatalogPick] {
        get { catalogPicks ?? [] }
        set { catalogPicks = newValue }
    }
    var needsCalendar: Bool { showFeed || selected.contains { !$0.info.journal } }
    mutating func savePick(_ pick: CatalogPick) {
        var list = selected
        if let i = list.firstIndex(where: { $0.id == pick.id }) { list[i] = pick }
        else { list.insert(pick, at: 0) }
        selected = list
    }
}

struct CatalogSelection: Identifiable {
    let venue: Venue
    let event: ConferenceDeadline?
    var id: String { event?.id ?? venue.id }
    var summary: String {
        if let event { return event.conference + " · " + event.shortStage }
        return venue.info.title
    }
}
