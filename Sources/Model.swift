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

    init(tab: AddTab, zone: String, now: Date) {
        filter = CatalogSearch(tab: tab)
        draft = ItemDraft(defaultZone: zone, now: now)
    }

    func setTab(_ tab: AddTab) {
        guard tab != filter.tab else { return }
        byTab[filter.tab] = filter
        filter = byTab[tab] ?? CatalogSearch(tab: tab)
        message = nil
        expanded = []
    }

    func reset() {
        filter = CatalogSearch(tab: filter.tab)
        expanded = []
        message = nil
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
    @Published var adding: AddSession?
    @Published var goalEditor: CatalogPick?
    @Published var pendingDelete: PersonalItem?
    @Published var notice: String?
    @Published var revealEntryID: String?
    @Published var months: Int { didSet { defaults.set(months, forKey: "months") } }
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
    var events: [ConferenceDeadline] { catalog.sourceCount > 0 ? catalog.automatic : legacy }
    var picks: [ResolvedPick] { library.selected.map { $0.resolve(in: catalog, at: now) } }
    var entries: [DisplayEntry] {
        library.entries(events: events, now: now, months: months, zone: zone, picks: picks)
    }
    var futureEvents: [ConferenceDeadline] { events.filter { $0.date > now } }
    var selectedIDs: Set<String> {
        var selected = Set(futureEvents.filter { library.shows($0) }.map(\.id))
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
        let value = defaults.object(forKey: "months") as? Int
        months = value.flatMap { [0, 3, 6].contains($0) ? $0 : nil } ?? 6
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
                    legacy = parsed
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
        guard live, library.needsCalendar, !loading else { return }
        if let attempt = lastAttempt, (0..<3600).contains(now.timeIntervalSince(attempt)) { return }
        if !seedOnly, let lastUpdated, (0..<86400).contains(now.timeIntervalSince(lastUpdated)) { return }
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
        let toggled = library.needsCalendar != proposed.needsCalendar
        library = proposed
        storageIssue = nil
        if live { now = Date() }
        if toggled {
            if library.needsCalendar {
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
        guard canOpenEditor else { return }
        if live { now = Date() }
        lastAddition = nil
        adding = AddSession(tab: tab, zone: zoneID, now: now)
        if tab == .conference { refreshBrowsingData() }
    }

    func refreshBrowsingData() {
        guard live, !loading, !library.needsCalendar else { return }
        if let lastAttempt, Date().timeIntervalSince(lastAttempt) < 3600 { return }
        if seedOnly || (lastUpdated ?? .distantPast).timeIntervalSinceNow < -86400 { refresh() }
    }

    func browseVenue(_ id: String?, fallback: String) {
        let info = id.flatMap { catalog.byID[$0]?.info }
        openAdd()
        adding?.filter.query = info?.title ?? fallback
        adding?.filter.area = info?.areas.first ?? ""
        if let id { adding?.expanded.insert(id) }
    }

    func findVenue() {
        if let adding {
            if adding.filter.tab == .manual { adding.setTab(.conference) }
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
        guard canOpenEditor else { return }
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
        if adding != nil {
            if item.visible { lastAddition = DisplayEntry.personal(item).id }
            finishAdding()
        } else if !managing && item.visible { revealEntryID = DisplayEntry.personal(item).id }
    }

    @discardableResult func add(_ choice: CatalogSelection) -> Bool {
        guard !selectedIDs.contains(choice.id) else { return true }
        if let event = choice.event {
            guard event.date > (live ? Date() : now), event.seriesID == choice.venue.id else { return false }
        }
        let new = CatalogPick(venue: choice.venue, event: choice.event)
        let automatic = choice.event.map { event in
            catalog.automaticIDs.contains(event.id) && library.showFeed && (event.stage == .abstract ? library.showAbstracts : library.showPapers)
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
        let matched = picks.filter { row in
            if let event = choice.event { return row.event?.id == event.id }
            return row.id == choice.id
        }.map(\.id)
        guard update({ settings in
            settings.selected.removeAll { matched.contains($0.id) }
            if let event = choice.event, catalog.automaticIDs.contains(event.id) {
                settings.hideAutomatic(event)
            }
        }) else { return false }
        if lastAddition == "feed-" + choice.id || matched.contains(where: { lastAddition == "catalog-" + $0 }) { lastAddition = nil }
        adding?.message = "已从主页移除 " + choice.summary
        return true
    }

    func removePick(_ row: ResolvedPick) {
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
        guard canOpenEditor else { return }
        managing.toggle()
        notice = nil
    }
}
