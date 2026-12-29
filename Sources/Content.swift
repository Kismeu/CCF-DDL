import Foundation

struct CachedFeed: Codable {
    let text: String
    let fetchedAt: Date
}

enum ClockZone {
    static let beijing = "Asia/Shanghai"
    static let newYork = "America/New_York"
    static let system = "system"
    static let choices = [beijing, newYork, "America/Los_Angeles", "Etc/GMT+12", "UTC", system]

    static func resolve(_ id: String) -> TimeZone {
        id == system ? .autoupdatingCurrent : (TimeZone(identifier: id) ?? .autoupdatingCurrent)
    }

    static func label(_ id: String) -> String {
        switch id {
        case beijing: return "北京时间"
        case newYork: return "纽约时间"
        case "America/Los_Angeles": return "太平洋时间"
        case "Etc/GMT+12": return "AoE (UTC−12)"
        case "UTC", "GMT": return "UTC"
        case system: return "系统时区"
        default: return id
        }
    }

    static func calendar(_ zone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "zh_CN")
        c.timeZone = zone
        return c
    }

    static func string(_ date: Date, in zone: TimeZone, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.calendar = calendar(zone)
        f.timeZone = zone
        f.dateFormat = format
        return f.string(from: date)
    }

    // Keep the displayed year, month, day and clock time when the input zone changes.
    static func keepingWallTime(_ date: Date, from old: TimeZone, to new: TimeZone) -> Date? {
        let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute]
        let parts = calendar(old).dateComponents(fields, from: date)
        let target = calendar(new)
        guard let result = target.date(from: parts), target.dateComponents(fields, from: result) == parts else { return nil }
        return result
    }
}

enum FormIssue: LocalizedError {
    case missingTitle, invalidURL, pastDate, unsupportedFile
    var errorDescription: String? {
        switch self {
        case .missingTitle: return "请填写标题。"
        case .invalidURL: return "请填写有效的网页地址，例如 https://example.com。"
        case .pastDate: return "请选择未来的截止时间，或关闭倒计时作为常驻备注。"
        case .unsupportedFile: return "本地内容文件无法读取。已保留原文件，暂时无法保存更改。"
        }
    }
}

struct PersonalItem: Codable, Identifiable, Equatable {
    let id: UUID
    var title: String
    var note: String
    var date: Date?
    var entryZone: String?
    var url: URL?
    var visible: Bool
}

struct ItemDraft: Identifiable {
    let id: UUID
    let isEditing: Bool
    var title: String
    var note: String
    var hasDeadline: Bool
    var date: Date
    var zoneID: String
    var link: String
    var visible: Bool

    init(item: PersonalItem? = nil, defaultZone: String, now: Date = Date()) {
        id = item?.id ?? UUID()
        isEditing = item != nil
        title = item?.title ?? ""
        note = item?.note ?? ""
        hasDeadline = item == nil || item?.date != nil
        let id = item?.entryZone ?? defaultZone
        zoneID = id
        let calendar = ClockZone.calendar(ClockZone.resolve(id))
        let nextWeek = calendar.date(byAdding: .day, value: 7, to: now) ?? now.addingTimeInterval(7 * 86400)
        date = item?.date ?? calendar.date(bySettingHour: 23, minute: 59, second: 0, of: nextWeek) ?? nextWeek
        link = item?.url?.absoluteString ?? ""
        visible = item?.visible ?? true
    }

    static func webURL(_ address: String) throws -> URL? {
        let raw = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty { return nil }
        guard !raw.contains(where: { $0.isWhitespace || $0.isNewline }),
              !raw.contains("\\") else { throw FormIssue.invalidURL }
        let candidate = raw.contains("://") ? raw : "https://" + raw
        guard let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(), ["http","https"].contains(scheme),
              let host = url.host, !host.isEmpty, host.contains(".") || host == "localhost" || host.contains(":"),
              !host.hasPrefix("."), !host.hasSuffix("."), !host.contains(".."),
              url.user == nil, url.password == nil else { throw FormIssue.invalidURL }
        return url
    }

    func makeItem(now: Date = Date()) throws -> PersonalItem {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw FormIssue.missingTitle }
        let exactMinute = Date(timeIntervalSince1970: floor(date.timeIntervalSince1970 / 60) * 60)
        if hasDeadline && exactMinute <= now { throw FormIssue.pastDate }
        let zone = zoneID == ClockZone.system ? TimeZone.current.identifier : zoneID
        return PersonalItem(id: id, title: trimmed, note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                            date: hasDeadline ? exactMinute : nil, entryZone: hasDeadline ? zone : nil,
                            url: try Self.webURL(link), visible: visible)
    }
}

extension ConferenceDeadline {
    // Calendar providers may issue new UIDs or change dates on refresh. Identify the
    // conference, milestone and round, so an intentionally hidden entry stays hidden.
    var displayKey: String {
        [conference, stage.rawValue, originalTitle].map {
            $0.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        }.joined(separator: "|")
    }
    var round: String? {
        if seriesID != nil { return roundName }
        guard let opening = originalTitle.firstIndex(of: "["), let closing = originalTitle.lastIndex(of: "]"),
              opening < closing else { return nil }
        let value = String(originalTitle[originalTitle.index(after: opening)..<closing])
        return ["regular round", "arr submission", ""].contains(value.lowercased()) ? nil : value
    }
    var shortStage: String { originalTitle.contains("ARR Submission") ? "ARR 投稿" : stage.label }
}

enum DisplayEntry: Identifiable {
    case subscribed(ConferenceDeadline)
    case personal(PersonalItem)
    case catalog(ResolvedPick)
    var id: String {
        switch self {
        case .subscribed(let event): return "feed-" + event.id
        case .personal(let item): return "own-" + item.id.uuidString
        case .catalog(let row): return "catalog-" + row.id
        }
    }
    var date: Date? {
        switch self {
        case .subscribed(let event): return event.date
        case .personal(let item): return item.date
        case .catalog(let row): return row.date
        }
    }
    var title: String {
        switch self {
        case .subscribed(let event): return event.conference
        case .personal(let item): return item.title
        case .catalog(let row): return row.title
        }
    }
    var subtitle: String {
        switch self {
        case .subscribed(let event): return event.round ?? ""
        case .personal(let item): return item.note
        case .catalog(let row): return row.subtitle
        }
    }
    var badge: String {
        switch self {
        case .subscribed(let event): return event.shortStage
        case .personal(let item): return item.date == nil ? "常驻备注" : "自定义"
        case .catalog(let row): return row.badge
        }
    }
    var milestone: ConferenceDeadline? {
        switch self {
        case .subscribed(let event): return event
        case .catalog(let row): return row.event
        case .personal: return nil
        }
    }
    var seriesID: String? {
        switch self {
        case .subscribed(let event): return event.seriesID
        case .catalog(let row): return row.info.journal ? nil : row.info.id
        case .personal: return nil
        }
    }
    var url: URL? {
        let value: URL?
        switch self {
        case .subscribed(let event): value = event.url
        case .personal(let item): value = item.url
        case .catalog(let row): value = row.event?.url ?? row.info.url
        }
        guard let url = value, let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host?.isEmpty == false else { return nil }
        return url
    }
}

struct ContentLibrary: Codable, Equatable {
    var version = 1
    var items = [PersonalItem]()
    var showFeed = true
    var showAbstracts = true
    var showPapers = true
    var hidden = Set<String>()
    // Optional for reading v2 user libraries without modifying the original file.
    var catalogPicks: [CatalogPick]? = nil
    // Preserve explicit multi-select choices. Older libraries and fresh installs
    // use the original AI subscription without rewriting anyone's saved items.
    static let defaultAreas: Set<String> = ["AI"]
    var subscriptionAreas: Set<String>? = nil
    var stoppedConferences: Set<String>? = nil
    var activeAreas: Set<String> {
        let chosen = (subscriptionAreas ?? []).intersection(Area.ordered)
        return chosen.isEmpty ? Self.defaultAreas : chosen
    }

    func stopped(_ id: String) -> Bool { stoppedConferences?.contains(id) == true }

    mutating func stopConference(_ id: String) {
        var removed = stoppedConferences ?? []
        removed.insert(id)
        stoppedConferences = removed
        selected.removeAll { $0.info.id == id }
    }

    mutating func resumeConference(_ id: String) {
        stoppedConferences?.remove(id)
    }

    func shows(_ event: ConferenceDeadline) -> Bool {
        showFeed && !stopped(event.seriesID ?? "") &&
        (event.stage == .abstract ? showAbstracts : showPapers) && !isHidden(event)
    }

    func isHidden(_ event: ConferenceDeadline) -> Bool { hidden.contains(event.displayKey) || hidden.contains("id:" + event.id) }

    mutating func hideAutomatic(_ event: ConferenceDeadline) {
        hidden.insert("id:" + event.id)
        // Legacy ICS keys do not always encode the round. Preserve compatibility
        // for single-stage events without hiding an unrelated round.
        if event.seriesID == nil || event.roundName == nil { hidden.insert(event.displayKey) }
    }

    mutating func put(_ item: PersonalItem) {
        if let i = items.firstIndex(where: { $0.id == item.id }) { items[i] = item }
        else { items.insert(item, at: 0) }
    }

    func entries(events: [ConferenceDeadline], now: Date, months: Int, zone: TimeZone, picks: [ResolvedPick] = []) -> [DisplayEntry] {
        let end = months == 0 ? Date.distantFuture : (ClockZone.calendar(zone).date(byAdding: .month, value: months, to: now) ?? .distantFuture)
        var notes: [DisplayEntry] = []
        var timed: [DisplayEntry] = []
        for item in items where item.visible {
            if let due = item.date {
                if due > now && due <= end { timed.append(.personal(item)) }
            } else { notes.append(.personal(item)) }
        }
        var undated: [DisplayEntry] = []
        var shown = Set<String>()
        for row in picks where !row.expired {
            if let due = row.date {
                guard due > now && due <= end else { continue }
                if let event = row.event, !shown.insert(event.id).inserted { continue }
                timed.append(.catalog(row))
            } else { undated.append(.catalog(row)) }
        }
        for event in events where event.date > now && event.date <= end && shows(event) {
            if shown.insert(event.id).inserted { timed.append(.subscribed(event)) }
        }
        timed.sort {
            if $0.date == $1.date { return $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            return ($0.date ?? .distantPast) < ($1.date ?? .distantPast)
        }
        return notes + timed + undated
    }
}

struct LocalStore {
    let directory: URL
    var contentURL: URL { directory.appendingPathComponent("contents-v3.json") }
    var oldContentURL: URL { directory.appendingPathComponent("contents-v2.json") }
    var catalogURL: URL { directory.appendingPathComponent("catalog-v3.json") }
    var feedURL: URL { directory.appendingPathComponent("feed.json") }

    static var standard: LocalStore {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return LocalStore(directory: root.appendingPathComponent("CCFCountdown", isDirectory: true))
    }

    func read() throws -> ContentLibrary {
        let location = FileManager.default.fileExists(atPath: contentURL.path) ? contentURL : oldContentURL
        guard FileManager.default.fileExists(atPath: location.path) else { return ContentLibrary() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let library = try decoder.decode(ContentLibrary.self, from: Data(contentsOf: location))
        guard library.version == 1, Set(library.items.map(\.id)).count == library.items.count,
              Set(library.selected.map(\.id)).count == library.selected.count else { throw FormIssue.unsupportedFile }
        return library
    }

    func write(_ content: ContentLibrary) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(content).write(to: contentURL, options: .atomic)
    }
}

struct Remaining {
    let number: String
    let unit: String
    let additionalMinutes: Int?
    let soon: Bool
    var spoken: String {
        if let extra = additionalMinutes { return number + " 小时 " + String(extra) + " 分钟" }
        return (number == "<1" ? "不到 1" : number) + " " + unit
    }

    init(until deadline: Date, now: Date) {
        let seconds = max(0, deadline.timeIntervalSince(now))
        soon = seconds <= 7 * 86_400
        if seconds >= 86_400 {
            number = String(DeadlineParser.remainingDays(until: deadline, now: now))
            unit = "天"
            additionalMinutes = nil
        } else if seconds >= 3_600 {
            number = String(Int(seconds / 3_600))
            let minutes = Int(seconds / 60) % 60
            unit = minutes == 0 ? "小时" : "时"
            additionalMinutes = minutes == 0 ? nil : minutes
        } else {
            number = seconds > 0 && seconds < 60 ? "<1" : String(Int(seconds / 60))
            unit = "分钟"
            additionalMinutes = nil
        }
    }
}
