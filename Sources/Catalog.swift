import Foundation

enum Area {
    static let ordered = ["AI", "CG", "DB", "SE", "SC", "DS", "NW", "CT", "HI", "MX"]
    static let short = [
        "AI": "人工智能", "CG": "图形学与多媒体", "DB": "数据库与检索", "SE": "软件工程",
        "SC": "网络与信息安全", "DS": "体系结构", "NW": "计算机网络", "CT": "计算机科学理论",
        "HI": "人机交互", "MX": "交叉与新兴"
    ]
    static let names = [
        "AI": "人工智能", "CG": "计算机图形学与多媒体", "DB": "数据库、数据挖掘与内容检索",
        "SE": "软件工程、系统软件与程序设计语言", "SC": "网络与信息安全",
        "DS": "计算机体系结构、并行与分布计算、存储系统", "NW": "计算机网络", "CT": "计算机科学理论",
        "HI": "人机交互与普适计算", "MX": "交叉、综合与新兴"
    ]
    static func display(_ code: String) -> String { short[code] ?? code }

    static func sorted(_ codes: Set<String>) -> [String] {
        ordered.filter(codes.contains)
    }

    static func summary(_ codes: Set<String>) -> String {
        let values = sorted(codes)
        switch values.count {
        case 0, ordered.count: return "全部方向"
        case 1: return display(values[0])
        case 2: return values.joined(separator: " + ")
        default: return "已选 " + String(values.count) + " 个方向"
        }
    }

    static func description(_ codes: Set<String>) -> String {
        codes.isEmpty ? "全部方向" : sorted(codes).map(display).joined(separator: "、")
    }
}

struct VenueInfo: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let full: String
    let rank: String
    let areas: [String]
    var aliases: [String]
    var url: URL?
    var journal: Bool { id.hasPrefix("journal/") }
    var areaLabel: String { areas.map { Area.display($0) }.joined(separator: " / ") }
    var grade: String { ["A","B","C"].contains(rank) ? "CCF " + rank : "未分级" }
}

struct Venue: Identifiable {
    let info: VenueInfo
    let milestones: [ConferenceDeadline]
    let years: Set<Int>
    let shortKey: String
    let searchKeys: [String]
    let textIndex: String
    let wordIndex: String
    var id: String { info.id }

    init(_ info: VenueInfo, milestones: [ConferenceDeadline] = [], years: Set<Int> = []) {
        self.info = info
        self.milestones = milestones.sorted {
            $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date
        }
        self.years = years
        self.shortKey = CatalogSearch.normalized(info.title)
        let aliases = info.aliases.filter { !$0.isEmpty }.map(CatalogSearch.normalized)
        self.searchKeys = [shortKey] + aliases
        let fields = [info.title, info.full] + info.aliases + info.areas.flatMap { [$0, Area.names[$0] ?? ""] }
        self.textIndex = fields.map(CatalogSearch.normalized).joined(separator: " ")
        self.wordIndex = fields.joined(separator: " ").lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init).joined(separator: " ")
    }
    func upcoming(_ now: Date) -> [ConferenceDeadline] { milestones.filter { $0.date > now } }
}

enum CatalogError: Error { case missing, malformed, incomplete }

private struct ConferenceSource: Decodable {
    struct Rating: Decodable { let ccf: String? }
    struct Edition: Decodable {
        struct Window: Decodable {
            let abstract_deadline: String?
            let deadline: String?
            let comment: String?
        }
        let id: String
        let year: Int
        let timezone: String
        let timeline: [Window]
        let link: String?
    }
    let title: String
    let description: String
    let rank: Rating
    let sub: String
    let dblp: String?
    let conference_key: String?
    let confs: [Edition]
}

struct CatalogIndex {
    let venues: [Venue]
    let byID: [String: Venue]
    let deadlines: [String: ConferenceDeadline]
    private let aEvents: [ConferenceDeadline]
    let aVenues: [Venue]

    func automatic(in areas: Set<String>) -> [ConferenceDeadline] {
        if areas.isEmpty || areas.isSuperset(of: Area.ordered) { return aEvents }
        return aEvents.filter { isAutomatic($0, in: areas) }
    }

    func isAutomatic(_ event: ConferenceDeadline, in areas: Set<String>) -> Bool {
        guard let key = event.seriesID, let venue = byID[key], venue.info.rank == "A" else { return false }
        return areas.isEmpty || !areas.isDisjoint(with: venue.info.areas)
    }
    let sourceCount: Int
    static let empty = CatalogIndex(venues: [], sourceCount: 0)
    static let endpoint = URL(string: "https://ccfddl.com/conference/allconf.json")!
    static let home = URL(string: "https://ccfddl.com/")!

    init(venues: [Venue], sourceCount: Int) {
        self.venues = venues
        self.sourceCount = sourceCount
        aVenues = venues.filter { !$0.info.journal && $0.info.rank == "A" }.sorted {
            if $0.shortKey != $1.shortKey { return $0.shortKey < $1.shortKey }
            return $0.id < $1.id
        }
        var lookup = [String:Venue]()
        var dates = [String:ConferenceDeadline]()
        var standard = [ConferenceDeadline]()
        for item in venues {
            lookup[item.id] = item
            for event in item.milestones {
                dates[event.id] = event
                if item.info.rank == "A" { standard.append(event) }
            }
        }
        byID = lookup
        deadlines = dates
        aEvents = standard.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
    }

    static func resource(_ name: String) -> URL? {
        #if CHECKS
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources").appendingPathComponent(name + ".json")
        #else
        return Bundle.main.url(forResource: name, withExtension: "json")
        #endif
    }

    static let directory: [String: VenueInfo] = {
        guard let url = resource("directory"),
              let data = try? Data(contentsOf: url),
              let rows = try? JSONDecoder().decode([VenueInfo].self, from: data) else { return [:] }
        return Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { previous, _ in previous })
    }()

    static func checkedLink(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http","https"].contains(url.scheme?.lowercased() ?? ""), url.host?.isEmpty == false,
              url.user == nil, url.password == nil else { return nil }
        return url
    }

    // The feed uses local Gregorian date components and a separate, per-edition time zone.
    // Reject malformed days and spring-forward gaps instead of normalizing them silently.
    static func parseDate(_ raw: String?, using calendar: Calendar) -> Date? {
        guard let raw else { return nil }
        let bytes = Array(raw.utf8)
        guard bytes.count == 19, bytes[4] == 45, bytes[7] == 45,
              bytes[10] == 32 || bytes[10] == 84, bytes[13] == 58, bytes[16] == 58 else { return nil }
        func number(_ pos: Int, _ length: Int = 2) -> Int? {
            var n = 0
            for i in pos..<(pos + length) {
                guard (48...57).contains(bytes[i]) else { return nil }
                n = n * 10 + Int(bytes[i] - 48)
            }
            return n
        }
        guard let y = number(0,4), let mo = number(5), let d = number(8),
              let h = number(11), let m = number(14), let s = number(17),
              (1900...9999).contains(y), (1...12).contains(mo), (1...31).contains(d), h < 24, m < 60, s < 60 else { return nil }
        let parts = DateComponents(year: y, month: mo, day: d, hour: h, minute: m, second: s)
        guard let result = calendar.date(from: parts),
              calendar.dateComponents([.year,.month,.day,.hour,.minute,.second], from: result) == parts else { return nil }
        return result
    }

    static func decode(_ data: Data, validate: Bool = true) throws -> CatalogIndex {
        let source = try JSONDecoder().decode([ConferenceSource].self, from: data)
        guard !source.isEmpty else { throw CatalogError.malformed }
        var items = [Venue]()
        var found = Set<String>()
        var eventKeys = Set<String>()
        var calendars = [String: Calendar]()
        var validSourceCount = 0
        for series in source {
            let fallback = series.sub + "/" + CatalogSearch.normalized(series.title)
            let id = series.conference_key.flatMap { $0.isEmpty ? nil : $0 } ?? fallback
            guard !series.title.isEmpty, !id.hasPrefix("journal/"), found.insert(id).inserted else { throw CatalogError.malformed }
            let official = directory[id]
            let title = series.title
            var aliases = official?.aliases ?? []
            aliases += [official?.title, official?.full, series.dblp, id.split(separator: "/").last.map(String.init)].compactMap { $0 }
            let area = official?.areas ?? [series.sub]
            let rank = official?.rank ?? series.rank.ccf ?? "N"
            let latest = series.confs.max { $0.year < $1.year }
            let metadata = VenueInfo(id: id, title: title, full: series.description,
                                     rank: rank, areas: area, aliases: aliases, url: checkedLink(latest?.link))
            var events: [ConferenceDeadline] = []
            for edition in series.confs {
                let name = title + " " + String(edition.year)
                guard !edition.id.isEmpty else { continue }
                if calendars[edition.timezone] == nil, let zone = DeadlineParser.timezone(edition.timezone) {
                    calendars[edition.timezone] = ClockZone.calendar(zone)
                }
                guard let calendar = calendars[edition.timezone] else { continue }
                let link = checkedLink(edition.link)
                let windows = edition.timeline
                for (i, window) in windows.enumerated() {
                    let abstract = parseDate(window.abstract_deadline, using: calendar)
                    let paper = parseDate(window.deadline, using: calendar)
                    let remark = window.comment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let numbered = windows.count > 1 ? "第 " + String(i + 1) + " 轮" : nil
                    let round: String?
                    if remark.isEmpty || remark.lowercased() == "regular round" || remark == "ARR Submission" || remark.count > 42 {
                        round = numbered
                    } else if windows.count > 1 {
                        let text = remark.lowercased()
                        if text.contains("round") || text.contains("cycle") || text.contains("submission #") { round = numbered }
                        else { round = (numbered ?? "") + " · " + remark }
                    } else { round = remark }
                    for (stage, stamp) in [(DeadlineStage.abstract, abstract), (.paper, paper)] {
                        guard let date = stamp else { continue }
                        let key = id + "|" + edition.id + "|" + String(i) + "|" + stage.rawValue
                        guard eventKeys.insert(key).inserted else { throw CatalogError.malformed }
                        let original = name + (stage == .abstract ? " Abstract Deadline" : " Deadline") + (remark.isEmpty ? "" : " [" + remark + "]")
                        var deadline = ConferenceDeadline(id: key, conference: name, originalTitle: original,
                            stage: stage, date: date, originalZone: edition.timezone, url: link, note: remark)
                        deadline.seriesID = id
                        deadline.editionYear = edition.year
                        deadline.roundName = round
                        deadline.priorAbstract = stage == .paper ? abstract : nil
                        events.append(deadline)
                    }
                }
            }
            if !events.isEmpty { validSourceCount += 1 }
            items.append(Venue(metadata, milestones: events, years: Set(series.confs.map(\.year))))
        }
        if validate {
            guard source.count >= 250, validSourceCount >= 200, found.contains("AI/icml"),
                  found.contains("DB/sigmod"), eventKeys.count > 1000 else { throw CatalogError.incomplete }
        }
        for (id, info) in directory where !found.contains(id) { items.append(Venue(info)) }
        return CatalogIndex(venues: items, sourceCount: source.count)
    }

    static func fetch() async throws -> (Data, CatalogIndex) {
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              data.count < 14_000_000 else { throw URLError(.badServerResponse) }
        try Task.checkCancellation()
        return (data, try decode(data))
    }
}

enum AddTab: String, CaseIterable, Identifiable {
    case conference = "会议", journal = "期刊", manual = "自定义"
    var id: Self { self }
}

enum CatalogScope: String, CaseIterable, Identifiable {
    case any = "全部状态", scheduled = "有截止日期", pending = "暂无日期", saved = "已添加", available = "未添加"
    var id: Self { self }
}

struct CatalogResult: Identifiable {
    let venue: Venue
    let dates: [ConferenceDeadline]
    let score: Int
    var id: String { venue.id }
}

struct CatalogSearch: Hashable {
    var tab: AddTab = .conference
    var query = ""
    var ranks: Set<String> = []
    var areas: Set<String> = []
    var scope = CatalogScope.any

    static func normalized(_ s: String) -> String {
        let compact = s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                                locale: Locale(identifier: "en_US_POSIX"))
        return String(compact.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }

    var isFiltered: Bool { !query.isEmpty || !ranks.isEmpty || !areas.isEmpty || scope != .any }

    func results(_ index: CatalogIndex, now: Date, selected: Set<String>) -> [CatalogResult] {
        if tab == .manual { return [] }
        var words = query.split(whereSeparator: { $0.isWhitespace }).map { Self.normalized(String($0)) }.filter { !$0.isEmpty }
        var year: Int?
        if tab == .conference, let last = words.last, last.count >= 4, let y = Int(last.suffix(4)), (2000...2100).contains(y) {
            year = y
            words.removeLast()
            if last.count > 4 { words.append(String(last.dropLast(4))) }
        }
        let normalized = words.joined()
        let nameWords = words.filter { !["ieee", "acm", "aaai", "usenix"].contains($0) }
        let filtering = !normalized.isEmpty
        var hits = [CatalogResult]()
        for venue in index.venues {
            let info = venue.info
            guard info.journal == (tab == .journal), ranks.isEmpty || ranks.contains(info.rank),
                  areas.isEmpty || !areas.isDisjoint(with: info.areas) else { continue }
            if let year, !venue.years.contains(year) { continue }
            var score = 0
            if filtering {
                if venue.shortKey == normalized { score = 0 }
                else if venue.searchKeys.contains(normalized) { score = 1 }
                else if !nameWords.isEmpty && nameWords.joined() == venue.shortKey && words.allSatisfy({ venue.textIndex.contains($0) }) { score = 1 }
                else if venue.shortKey.hasPrefix(normalized) { score = 2 }
                else if venue.shortKey.contains(normalized) { score = 3 }
                else if words.allSatisfy({ word in
                    if word.utf8.count <= 4 { return venue.wordIndex.contains(word) || venue.searchKeys.contains(word) }
                    return venue.textIndex.contains(word)
                }) { score = 4 }
                else { continue }
            }
            let future = venue.milestones.filter { $0.date > now && (year == nil || $0.editionYear == year) }
            let dates: [ConferenceDeadline]
            switch scope {
            case .any: dates = future
            case .scheduled: if future.isEmpty { continue }; dates = future
            case .pending: if !future.isEmpty { continue }; dates = []
            case .saved, .available:
                let wanted = scope == .saved
                if future.isEmpty {
                    guard selected.contains(venue.id) == wanted else { continue }
                    dates = []
                } else {
                    dates = future.filter { selected.contains($0.id) == wanted }
                    if dates.isEmpty { continue }
                }
            }
            hits.append(CatalogResult(venue: venue, dates: dates, score: score))
        }
        return hits.sorted { a,b in
            if a.score != b.score { return a.score < b.score }
            let first = a.dates.first?.date ?? .distantFuture
            let second = b.dates.first?.date ?? .distantFuture
            if first != second { return first < second }
            if a.venue.info.rank != b.venue.info.rank { return a.venue.info.rank < b.venue.info.rank }
            if a.venue.shortKey != b.venue.shortKey { return a.venue.shortKey < b.venue.shortKey }
            return a.id < b.id
        }
    }
}
