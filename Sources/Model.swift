import AppKit
import Combine
import Foundation

@MainActor final class AddSession: ObservableObject, Identifiable {
    let id = UUID()
    @Published var filter: CatalogSearch
    @Published var draft: ItemDraft
    @Published var expanded = Set<String>()
    @Published var message: String?
    @Published var focusRequest = 0
    private var byTab = [AddTab: CatalogSearch]()

    private let preferences: UserDefaults?
    private static func preferenceKey(_ tab: AddTab) -> String {
        tab == .journal ? "catalog.journal" : "catalog.conference"
    }

    init(tab: AddTab, zone: String, now: Date, preferences: UserDefaults? = nil) {
        self.preferences = preferences
        for kind in [AddTab.conference, .journal] {
            let saved = preferences?.stringArray(forKey: Self.preferenceKey(kind) + ".areas") ?? []
            let ranks = preferences?.stringArray(forKey: Self.preferenceKey(kind) + ".ranks") ?? []
            let allowed = kind == .journal ? ["A","B","C"] : ["A","B","C","N"]
            byTab[kind] = CatalogSearch(tab: kind, ranks: Set(ranks).intersection(allowed),
                                       areas: Set(saved).intersection(Area.ordered))
        }
        filter = byTab[tab] ?? CatalogSearch(tab: tab)
        draft = ItemDraft(defaultZone: zone, now: now)
    }

    // Save only deliberate filter changes. Opening a particular meeting from
    // the home window can temporarily narrow the search, without losing the selection.
    func chooseAreas(_ codes: Set<String>) {
        guard filter.tab != .manual else { return }
        filter.areas = codes.intersection(Area.ordered)
        preferences?.set(Area.sorted(filter.areas), forKey: Self.preferenceKey(filter.tab) + ".areas")
    }

    func chooseRanks(_ ranks: Set<String>) {
        guard filter.tab != .manual else { return }
        let allowed = filter.tab == .journal ? ["A","B","C"] : ["A","B","C","N"]
        filter.ranks = ranks.intersection(allowed)
        preferences?.set(filter.ranks.sorted(), forKey: Self.preferenceKey(filter.tab) + ".ranks")
    }

    func setTab(_ tab: AddTab) {
        guard tab != filter.tab else { return }
        byTab[filter.tab] = filter
        filter = byTab[tab] ?? CatalogSearch(tab: tab)
        message = nil
        expanded = []
    }

    func reset() {
        chooseAreas([])
        chooseRanks([])
        filter = CatalogSearch(tab: filter.tab)
        expanded = []
        message = nil
    }
}

enum UpdateSchedule {
    static let week: TimeInterval = 7 * 24 * 60 * 60
    static func due(at now: Date, lastSuccess: Date?, lastAttempt: Date?, bundledOnly: Bool) -> Bool {
        if let attempt = lastAttempt, (0..<3600).contains(now.timeIntervalSince(attempt)) { return false }
        if !bundledOnly, let success = lastSuccess, (0..<week).contains(now.timeIntervalSince(success)) { return false }
        return true
    }
}

@MainActor
final class CountdownModel: ObservableObject {
    @Published private(set) var catalog = CatalogIndex.empty
    @Published private(set) var library = ContentLibrary()
    @Published private(set) var now = Date()
    @Published private(set) var loading = false
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var seedOnly = false
    @Published private(set) var feedIssue: String?
    @Published private(set) var storageIssue: String?
    @Published var managing = false
    @Published var editor: ItemDraft?
    @Published var adding: AddSession? {
        didSet { onDirectoryChange?(adding) }
    }
    var onDirectoryChange: ((AddSession?) -> Void)?
    @Published var goalEditor: CatalogPick?
    @Published var pendingDelete: PersonalItem?
    @Published var notice: String?
    @Published var revealEntryID: String?
    @Published var months: Int { didSet { defaults.set(months, forKey: "homeRange31") } }
    @Published var zoneID: String { didSet { defaults.set(zoneID, forKey: "timezone") } }

    private let store: LocalStore
    private let defaults: UserDefaults
    private let live: Bool
    private var lastAttempt: Date?
    private var timer: Timer?
    private var listeners: [(NotificationCenter, NSObjectProtocol)] = []
    private var download: Task<Void, Never>?
    private var hasUnreadableFile = false
    private var lastAddition: String?
    private var legacy: [ConferenceDeadline] = []

    var zone: TimeZone { ClockZone.resolve(zoneID) }
    var zoneLabel: String { ClockZone.label(zoneID) }
    var eligibleConferences: [Venue] {
        let areas = library.activeAreas
        return catalog.aVenues.filter { !areas.isDisjoint(with: $0.info.areas) }
    }
    var followedConferences: [Venue] {
        guard library.showFeed else { return [] }
        return eligibleConferences.filter { !library.stopped($0.id) }
    }
    var activeCalendar: Bool {
        hasUpdates(in: library)
    }
    private func hasUpdates(in content: ContentLibrary) -> Bool {
        if content.selected.contains(where: { !$0.info.journal }) { return true }
        guard content.showFeed else { return false }
        let areas = content.activeAreas
        return catalog.aVenues.contains { !areas.isDisjoint(with: $0.info.areas) && !content.stopped($0.id) }
    }
    var events: [ConferenceDeadline] {
        let areas = library.activeAreas
        if catalog.sourceCount == 0 { return areas.contains("AI") ? legacy.filter { !library.stopped($0.seriesID ?? "") } : [] }
        return catalog.automatic(in: areas).filter { !library.stopped($0.seriesID ?? "") }
    }

    // Unpublished dates are represented once per series, below dated events.
    // A user who hides one stage does not get an extra undated row in its place.
    var waitingConferences: [Venue] {
        let dated = Set(futureEvents.compactMap(\.seriesID))
        return followedConferences.filter { !dated.contains($0.id) }
    }

    func isSubscribed(_ venue: Venue) -> Bool {
        library.showFeed && venue.info.rank == "A" && !venue.info.journal &&
            !library.activeAreas.isDisjoint(with: venue.info.areas) && !library.stopped(venue.id)
    }

    @discardableResult func stopTracking(_ venue: Venue) -> Bool {
        guard !venue.info.journal, update({ $0.stopConference(venue.id) }) else { return false }
        let message = "已停止跟踪 " + venue.info.title + "，可在「管理」中重新勾选。"
        notice = message
        adding?.message = message
        lastAddition = nil
        return true
    }

    @discardableResult func resumeTracking(_ venue: Venue) -> Bool {
        guard !venue.info.journal, update({ settings in
            settings.resumeConference(venue.id)
            for event in venue.milestones {
                settings.hidden.remove(event.displayKey)
                settings.hidden.remove("id:" + event.id)
            }
        }) else { return false }
        notice = nil
        adding?.message = "已恢复 " + venue.info.title + " 的自动订阅"
        return true
    }

    func setSubscriptionAreas(_ areas: Set<String>) {
        let chosen = areas.intersection(Area.ordered)
        guard !chosen.isEmpty else { return }
        update { $0.subscriptionAreas = chosen }
    }
    var picks: [ResolvedPick] { library.selected.map { $0.resolve(in: catalog, at: now) } }
    var entries: [DisplayEntry] {
        let chosen = picks
        let active = events
        var result = library.entries(events: active, now: now, months: months, zone: zone, picks: chosen)
        if months == 0 && library.showFeed {
            let alreadyVisible = Set(result.compactMap(\.seriesID))
            let dated = Set(active.lazy.filter { $0.date > self.now }.compactMap(\.seriesID))
            for venue in followedConferences where !alreadyVisible.contains(venue.id) && !dated.contains(venue.id) {
                let record = CatalogPick(venue: venue)
                result.append(.catalog(ResolvedPick(saved: record, info: venue.info, event: nil, now: now)))
            }
        }
        return result
    }
    var futureEvents: [ConferenceDeadline] { events.filter { $0.date > now } }
    var selectedIDs: Set<String> {
        var selected = Set(futureEvents.filter { library.shows($0) }.map(\.id))
        if months == 0 { selected.formUnion(waitingConferences.map(\.id)) }
        for row in picks where !row.expired {
            if let event = row.event { selected.insert(event.id) }
            else if row.saved.original == nil { selected.insert(row.info.id) }
        }
        return selected
    }
    var updatedLabel: String {
        if loading { return "正在更新…" }
        if seedOnly { return "内置目录" }
        guard let lastUpdated else { return "等待更新" }
        let format = ClockZone.calendar(zone).isDate(lastUpdated, inSameDayAs: now) ? "'今天' HH:mm" : "M月d日 HH:mm"
        return ClockZone.string(lastUpdated, in: zone, format) + " 更新"
    }
    var canOpenEditor: Bool { editor == nil && adding == nil && goalEditor == nil && pendingDelete == nil }

    init(store: LocalStore = .standard, defaults: UserDefaults = .standard, live: Bool = true, now: Date = Date()) {
        self.store = store
        self.defaults = defaults
        self.live = live
        self.now = now
        // A deliberate 3.1 choice wins over the pre-upgrade range. The 3.1
        // catch-all default was never persisted, so it does not shadow either.
        months = ["homeRange31", "months"].compactMap { defaults.object(forKey: $0) as? Int }
            .first(where: { [0, 3, 6].contains($0) }) ?? 3
        let storedZone = defaults.string(forKey: "timezone") ?? ClockZone.beijing
        zoneID = storedZone == ClockZone.system || TimeZone(identifier: storedZone) != nil ? storedZone : ClockZone.beijing
        do { library = try store.read() }
        catch { hasUnreadableFile = true; storageIssue = FormIssue.unsupportedFile.localizedDescription }

        for url in [store.catalogURL, CatalogIndex.resource("allconf")].compactMap({ $0 }) {
            if let data = try? Data(contentsOf: url), let parsed = try? CatalogIndex.decode(data) {
                catalog = parsed
                seedOnly = url != store.catalogURL
                if !seedOnly {
                    lastUpdated = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                }
                break
            }
        }
        // The legacy AI-only feed is read only as a last resort, never overwritten.
        if catalog.sourceCount == 0 {
            catalog = CatalogIndex(venues: CatalogIndex.directory.values.map { Venue($0) }, sourceCount: 0)
            for url in [store.feedURL, CatalogIndex.resource("seed")].compactMap({ $0 }) {
                if let data = try? Data(contentsOf: url),
                   let saved = try? JSONDecoder().decode(CachedFeed.self, from: data),
                   let parsed = try? DeadlineParser.parse(saved.text) {
                    legacy = parsed.map { event in
                        var row = event
                        row.seriesID = catalog.aVenues.first {
                            $0.info.areas.contains("AI") && event.conference.hasPrefix($0.info.title + " ")
                        }?.id
                        return row
                    }
                    break
                }
            }
            seedOnly = true
            feedIssue = "完整会议日期暂不可用，请刷新目录。"
        }
        guard live else { return }
        let observations: [(NotificationCenter, Notification.Name)] = [
            (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
            (.default, .NSSystemClockDidChange),
            (.default, .NSSystemTimeZoneDidChange)
        ]
        for (center, name) in observations {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
            listeners.append((center, token))
        }
        tick()
    }

    func tick() {
        guard live else { return }
        now = Date()
        scheduleTick()
        refreshIfNeeded()
    }

    private func scheduleTick() {
        guard live else { return }
        timer?.invalidate()
        let dates = entries.compactMap(\.date)
        let wait = max(0.2, min(60, dates.min()?.timeIntervalSinceNow ?? 60))
        let timer = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        download?.cancel()
        download = nil
        for (center, token) in listeners { center.removeObserver(token) }
        listeners = []
    }

    func refreshIfNeeded() {
        guard live, activeCalendar, !loading,
              UpdateSchedule.due(at: now, lastSuccess: lastUpdated, lastAttempt: lastAttempt, bundledOnly: seedOnly) else { return }
        refresh()
    }

    func refresh() {
        guard live, !loading else { return }
        loading = true
        feedIssue = nil
        lastAttempt = Date()
        download = Task { [weak self] in
            do {
                let (data, updated) = try await CatalogIndex.fetch()
                guard !Task.isCancelled, let self else { return }
                guard updated.sourceCount >= self.catalog.sourceCount * 3 / 4 else { throw CatalogError.incomplete }
                self.catalog = updated
                self.lastUpdated = Date()
                self.now = Date()
                self.seedOnly = false
                do {
                    try FileManager.default.createDirectory(at: self.store.directory, withIntermediateDirectories: true)
                    try data.write(to: self.store.catalogURL, options: .atomic)
                } catch {
                    self.feedIssue = "会议已更新，暂时无法保存离线目录。"
                }
                self.scheduleTick()
                self.loading = false
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.feedIssue = self.catalog.sourceCount == 0 ? "会议目录暂不可用，请稍后重试。" : "更新失败，正在使用本地保存的会议日期。"
                self.loading = false
            }
        }
    }

    @discardableResult func update(_ change: (inout ContentLibrary) -> Void) -> Bool {
        guard !hasUnreadableFile else { return false }
        var proposed = library
        change(&proposed)
        guard proposed != library else { return true }
        do { try store.write(proposed) }
        catch {
            storageIssue = "未能保存，请检查本机存储空间和文件权限后重试。"
            return false
        }
        let toggled = activeCalendar != hasUpdates(in: proposed)
        library = proposed
        storageIssue = nil
        if live { now = Date() }
        if toggled {
            if activeCalendar {
                lastAttempt = nil
                refreshIfNeeded()
            } else if adding == nil {
                download?.cancel()
                download = nil
                loading = false
                feedIssue = nil
            }
        }
        scheduleTick()
        return true
    }

    func openAdd(_ tab: AddTab = .conference) {
        if let adding {
            adding.setTab(tab)
            onDirectoryChange?(adding)
            return
        }
        guard canOpenEditor else { return }
        if live { now = Date() }
        lastAddition = nil
        adding = AddSession(tab: tab, zone: zoneID, now: now, preferences: defaults)
        if tab == .conference { refreshBrowsingData() }
    }

    func refreshBrowsingData() {
        guard live, !loading, !activeCalendar,
              UpdateSchedule.due(at: Date(), lastSuccess: lastUpdated, lastAttempt: lastAttempt, bundledOnly: seedOnly) else { return }
        refresh()
    }

    func browseVenue(_ id: String?, fallback: String) {
        let info = id.flatMap { catalog.byID[$0]?.info }
        openAdd()
        adding?.filter.query = info?.title ?? fallback
        adding?.filter.areas = Set(info?.areas ?? [])
        adding?.filter.scope = .any
        adding?.filter.ranks = []
        if let id { adding?.expanded.insert(id) }
    }

    func findVenue() {
        if let adding {
            if adding.filter.tab == .manual { adding.setTab(.conference) }
            onDirectoryChange?(adding)
            adding.focusRequest += 1
        } else { openAdd() }
    }

    func finishAdding() {
        adding = nil
        if let lastAddition {
            managing = false
            revealEntryID = lastAddition
        }
        lastAddition = nil
    }

    func openEditor(_ item: PersonalItem? = nil) {
        guard editor == nil && goalEditor == nil && pendingDelete == nil else { return }
        editor = ItemDraft(item: item, defaultZone: zoneID, now: live ? Date() : now)
    }

    private func revealDate(_ date: Date?) {
        if let date, months != 0, let end = ClockZone.calendar(zone).date(byAdding: .month, value: months, to: now), date > end {
            months = 0
            notice = "已切换到「全部」，以显示较远的截止日期。"
        } else { notice = nil }
    }

    func save(_ draft: ItemDraft) throws {
        let item = try draft.makeItem(now: live ? Date() : now)
        guard update({ $0.put(item) }) else {
            throw NSError(domain: "Content", code: 1, userInfo: [NSLocalizedDescriptionKey: storageIssue ?? "无法保存。"])
        }
        editor = nil
        if item.visible { revealDate(item.date) }
        if adding != nil && !draft.isEditing {
            if item.visible { lastAddition = DisplayEntry.personal(item).id }
            finishAdding()
        } else if !managing && item.visible { revealEntryID = DisplayEntry.personal(item).id }
    }

    @discardableResult func add(_ choice: CatalogSelection) -> Bool {
        guard !selectedIDs.contains(choice.id) else { return true }
        if let event = choice.event {
            guard event.date > (live ? Date() : now), event.seriesID == choice.venue.id else { return false }
        }
        if choice.event == nil && !choice.venue.info.journal && !choice.venue.upcoming(now).isEmpty {
            adding?.message = "该届投稿已结束，请清除年份查看其他届次。"
            return false
        }
        let new = CatalogPick(venue: choice.venue, event: choice.event)
        let automatic = choice.event.map { event in
            isSubscribed(choice.venue) && (event.stage == .abstract ? library.showAbstracts : library.showPapers)
        } ?? false
        guard update({ settings in
            if let event = choice.event, automatic {
                settings.hidden.remove(event.displayKey)
                settings.hidden.remove("id:" + event.id)
            } else { settings.savePick(new) }
        }) else { return false }
        let resolved = new.resolve(in: catalog, at: now)
        revealDate(resolved.date)
        let rowID = automatic ? "feed-" + choice.id : "catalog-" + new.id
        if let adding {
            lastAddition = rowID
            adding.message = "已添加 " + choice.summary
        } else { revealEntryID = rowID }
        return true
    }

    @discardableResult func remove(_ choice: CatalogSelection) -> Bool {
        if choice.event == nil && isSubscribed(choice.venue) && !library.selected.contains(where: { $0.id == choice.id }) {
            return stopTracking(choice.venue)
        }
        let matched = picks.filter { row in
            if let event = choice.event { return row.event?.id == event.id }
            return row.id == choice.id
        }.map(\.id)
        guard update({ settings in
            settings.selected.removeAll { matched.contains($0.id) }
            if let event = choice.event, isSubscribed(choice.venue) {
                settings.hideAutomatic(event)
            }
        }) else { return false }
        if lastAddition == "feed-" + choice.id || matched.contains(where: { lastAddition == "catalog-" + $0 }) { lastAddition = nil }
        adding?.message = "已从主页移除 " + choice.summary
        return true
    }

    func removePick(_ row: ResolvedPick) {
        if row.event == nil, !row.info.journal, let venue = catalog.byID[row.info.id], isSubscribed(venue) {
            stopTracking(venue)
            return
        }
        if let event = row.event, let venue = catalog.byID[row.info.id] {
            if remove(CatalogSelection(venue: venue, event: event)) { notice = "已从主页移除，可在「添加」中重新选择。" }
        } else if update({ $0.selected.removeAll { $0.id == row.id } }) {
            notice = "已从主页移除，可在「添加」中重新选择。"
        }
    }

    func setGoal(for pick: CatalogPick, date: Date?, zoneID: String) throws {
        guard pick.info.journal, var current = library.selected.first(where: { $0.id == pick.id }) else { return }
        let time = date.map { Date(timeIntervalSince1970: floor($0.timeIntervalSince1970 / 60) * 60) }
        if let time, time <= (live ? Date() : now) { throw FormIssue.pastDate }
        current.goal = time
        current.goalZone = time == nil ? nil : (zoneID == ClockZone.system ? TimeZone.current.identifier : zoneID)
        guard update({ $0.savePick(current) }) else { throw FormIssue.unsupportedFile }
        goalEditor = nil
        revealDate(time)
        if !managing { revealEntryID = "catalog-" + current.id }
    }

    func setAutomatic(_ event: ConferenceDeadline, _ enabled: Bool) {
        update { library in
            if enabled {
                library.hidden.remove(event.displayKey)
                library.hidden.remove("id:" + event.id)
            } else {
                library.hideAutomatic(event)
            }
        }
    }

    func hide(_ entry: DisplayEntry) {
        switch entry {
        case .personal(var item):
            item.visible = false
            if update({ $0.put(item) }) { notice = "已隐藏。可在「管理」中重新显示。" }
        case .subscribed(let event):
            setAutomatic(event, false)
            if storageIssue == nil { notice = "已从主页移除，可在「添加」中重新选择。" }
        case .catalog(let item): removePick(item)
        }
    }

    func delete(_ item: PersonalItem) {
        if update({ $0.items.removeAll { $0.id == item.id } }) { pendingDelete = nil }
    }

    func toggleManagement() {
        guard editor == nil && pendingDelete == nil && goalEditor == nil else { return }
        managing.toggle()
        notice = nil
    }
}
