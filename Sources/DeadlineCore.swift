import Foundation

enum DeadlineStage: String, Codable {
    case abstract, paper
    var label: String { self == .abstract ? "摘要截止" : "全文截止" }
}

struct ConferenceDeadline: Identifiable, Codable, Equatable {
    let id: String
    let conference: String
    let originalTitle: String
    let stage: DeadlineStage
    let date: Date
    let originalZone: String
    let url: URL?
    let note: String
    var seriesID: String? = nil
    var editionYear: Int? = nil
    var roundName: String? = nil
    var priorAbstract: Date? = nil
    var stageLabel: String { originalTitle.contains("ARR Submission") ? "全文 / ARR 投稿" : stage.label }
}

enum DeadlineParser {
    enum ParseError: Error { case invalidCalendar, noDeadlineEvents }

    static func unfold(_ text: String) -> [String] {
        var lines: [String] = []
        for line in text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n") {
            if (line.hasPrefix(" ") || line.hasPrefix("\t")), !lines.isEmpty {
                lines[lines.count - 1] += line.dropFirst()
            } else { lines.append(line) }
        }
        return lines
    }

    // A TZID may itself contain ':', protected by quotes in RFC 5545.
    static func property(_ line: String) -> (name: String, parameters: [String: String], value: String)? {
        var quoted = false
        var separator: String.Index?
        for i in line.indices {
            if line[i] == "\"" { quoted.toggle() }
            if line[i] == ":" && !quoted { separator = i; break }
        }
        guard let separator else { return nil }
        let head = line[..<separator].components(separatedBy: ";")
        var params: [String: String] = [:]
        for param in head.dropFirst() {
            let parts = param.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { params[String(parts[0]).uppercased()] = String(parts[1]).trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
        }
        return (head[0].uppercased(), params, String(line[line.index(after: separator)...]))
    }

    static func unescape(_ s: String) -> String {
        var output = ""; var escaped = false
        for c in s {
            if escaped { output.append(c == "n" || c == "N" ? "\n" : c); escaped = false }
            else if c == "\\" { escaped = true }
            else { output.append(c) }
        }
        if escaped { output.append("\\") }
        return output
    }

    static func timezone(_ name: String) -> TimeZone? {
        if name == "AoE" { return TimeZone(secondsFromGMT: -12 * 3600) }
        if name == "PT" { return TimeZone(identifier: "America/Los_Angeles") }
        if name == "UTC" || name == "GMT" || name == "Z" { return TimeZone(secondsFromGMT: 0) }
        if let z = TimeZone(identifier: name) { return z }
        let expression = try! NSRegularExpression(pattern: "^(?:UTC|GMT)([+-])(\\d{1,2})(?::?(\\d{2}))?$")
        let ns = name as NSString
        if let match = expression.firstMatch(in: name, range: NSRange(location: 0, length: ns.length)) {
            let sign = ns.substring(with: match.range(at: 1)) == "+" ? 1 : -1
            let hours = Int(ns.substring(with: match.range(at: 2)))!
            let minutes = match.range(at: 3).location == NSNotFound ? 0 : Int(ns.substring(with: match.range(at: 3)))!
            guard hours <= 14, minutes < 60 else { return nil }
            return TimeZone(secondsFromGMT: sign * (hours * 3600 + minutes * 60))
        }
        return nil
    }

    static func date(_ value: String, timezone name: String?) -> Date? {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.isLenient = false
        if value.hasSuffix("Z") { format.timeZone = TimeZone(secondsFromGMT: 0); format.dateFormat = "yyyyMMdd'T'HHmmss'Z'" }
        else {
            // Never silently interpret a missing/unrecognised source zone as the local zone.
            guard let name, let zone = timezone(name) else { return nil }
            format.timeZone = zone
            format.dateFormat = value.count == 8 ? "yyyyMMdd" : "yyyyMMdd'T'HHmmss"
        }
        return format.date(from: value)
    }

    static func parse(_ text: String) throws -> [ConferenceDeadline] {
        let lines = unfold(text)
        guard lines.contains("BEGIN:VCALENDAR"), lines.contains("END:VCALENDAR") else { throw ParseError.invalidCalendar }
        var records: [ConferenceDeadline] = []
        var fields: [String: (params: [String: String], value: String)] = [:]
        var inside = false
        for line in lines {
            if line == "BEGIN:VEVENT" { fields = [:]; inside = true; continue }
            if line == "END:VEVENT" {
                inside = false
                guard let rawTitle = fields["SUMMARY"]?.value,
                      let start = fields["DTSTART"] else { continue }
                let title = unescape(rawTitle)
                let lower = title.lowercased()
                let stage: DeadlineStage
                if lower.contains("abstract deadline") { stage = .abstract }
                else if lower.contains("deadline") && !lower.contains("rebuttal") && !lower.contains("decision") && !lower.contains("camera") { stage = .paper }
                else { continue }
                guard let parsedDate = date(start.value, timezone: start.params["TZID"]) else { continue }
                let conference = fields["X-CCFDDL-CONFERENCE"].map { unescape($0.value) } ?? title.components(separatedBy: stage == .abstract ? " Abstract Deadline" : " Deadline")[0]
                let uid = fields["UID"]?.value ?? "\(conference)-\(stage.rawValue)-\(start.value)"
                let rawURL = fields["URL"].map { unescape($0.value) }
                let link = rawURL.flatMap(URL.init(string:)).flatMap { ["https", "http"].contains($0.scheme?.lowercased() ?? "") ? $0 : nil }
                records.append(ConferenceDeadline(id: uid, conference: conference, originalTitle: title, stage: stage, date: parsedDate, originalZone: start.params["TZID"] ?? "UTC", url: link, note: fields["DESCRIPTION"].map { unescape($0.value) } ?? ""))
                continue
            }
            if inside, let p = property(line) { fields[p.name] = (p.parameters, p.value) }
        }
        guard !records.isEmpty else { throw ParseError.noDeadlineEvents }
        var seen = Set<String>()
        return records.filter { seen.insert($0.id).inserted }.sorted { $0.date < $1.date }
    }

    static func upcoming(_ events: [ConferenceDeadline], now: Date, months: Int, zone: TimeZone) -> [ConferenceDeadline] {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let end = calendar.date(byAdding: .month, value: months, to: now)!
        return events.filter { $0.date > now && $0.date <= end }.sorted { $0.date < $1.date }
    }

    static func remainingDays(until date: Date, now: Date) -> Int { max(0, Int(ceil(date.timeIntervalSince(now) / 86400))) }
}

enum ParserChecks {
    static func run(fixture: String?) throws {
        func check(_ value: @autoclosure () -> Bool, _ message: String) { if !value() { fputs("FAIL: \(message)\n", stderr); exit(1) } }
        let iso = ISO8601DateFormatter()
        let aoe = DeadlineParser.date("20270104T235959", timezone: "UTC-12:00")!
        check(iso.string(from: aoe) == "2027-01-05T11:59:59Z", "UTC-12 conversion")
        check(DeadlineParser.date("20270104T235959", timezone: "AoE") == aoe, "AoE conversion")
        check(DeadlineParser.date("20270105T115959Z", timezone: nil) == aoe, "UTC Z conversion")
        check(iso.string(from: DeadlineParser.date("20270704T235959", timezone: "PT")!) == "2027-07-05T06:59:59Z", "Pacific DST conversion")
        check(DeadlineParser.date("20270104T235959", timezone: "Unknown") == nil, "Unknown timezone rejected")
        check(DeadlineParser.property("DTSTART;TZID=\"UTC-12:00\":20270104T235959")?.value == "20270104T235959", "Quoted TZID separator")
        check(DeadlineParser.unfold("SUMMARY:ICML\r\n  2027\r\n\t Deadline")[0] == "SUMMARY:ICML 2027 Deadline", "RFC line unfolding")
        check(DeadlineParser.remainingDays(until: aoe, now: aoe.addingTimeInterval(-1)) == 1, "Positive partial day rounds up")
        check(DeadlineParser.remainingDays(until: aoe, now: aoe.addingTimeInterval(1)) == 0, "Expired is zero")
        if let fixture {
            let events = try DeadlineParser.parse(String(contentsOfFile: fixture, encoding: .utf8))
            let now = iso.date(from: "2026-12-02T12:00:00Z")!
            let results = DeadlineParser.upcoming(events, now: now, months: 6, zone: TimeZone(identifier: "America/New_York")!)
            check(!results.isEmpty, "Future deadlines found")
            check(events.allSatisfy { !$0.originalTitle.lowercased().contains("rebuttal") && !$0.originalTitle.lowercased().contains("decision") }, "Review milestones excluded")
            check(Set(events.map(\.id)).count == events.count, "Unique event UIDs")
            print("Parsed \(events.count) submission milestones; \(results.count) upcoming within six months.")
            for event in results { print("\(event.conference) | \(event.stage.label) | \(iso.string(from: event.date))") }
        }
        print("PASS: timezone, unfolding, stage filtering, UID uniqueness, future-window and countdown checks")
    }
}
