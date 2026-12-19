import Foundation

/// An NWS coastal marine forecast zone.
struct MarineZone: Identifiable, Hashable {
    let code: String     // e.g. ANZ152
    let name: String
    let center: LatLon
    var id: String { code }
    var number: Int { Int(code.dropFirst(3)) ?? 0 }

    /// Gray, ME office zones covering the midcoast and nearby.
    static let all: [MarineZone] = [
        .init(code: "ANZ152", name: "Port Clyde to Cape Elizabeth", center: .init(lat: 43.80, lon: -69.70)),
        .init(code: "ANZ150", name: "Stonington to Port Clyde", center: .init(lat: 43.95, lon: -68.90)),
        .init(code: "ANZ151", name: "Penobscot Bay", center: .init(lat: 44.20, lon: -68.90)),
        .init(code: "ANZ153", name: "Casco Bay", center: .init(lat: 43.68, lon: -70.10)),
    ]
}

/// One forecast period ("TODAY", "TONIGHT", "SAT"...).
struct MarinePeriod: Identifiable {
    let name: String
    let text: String
    var id: String { name }

    var windRange: ClosedRange<Int>? {
        if let m = firstMatch(#"(\d+) to (\d+) kt"#), m.count == 2, let a = Int(m[0]), let b = Int(m[1]) { return a...max(a, b) }
        if let m = firstMatch(#"(?:around|up to|less than) (\d+) kt"#), let a = m.first.flatMap(Int.init) { return 0...a }
        return nil
    }

    var windDirection: String? {
        firstMatch(#"\b(N|NE|E|SE|S|SW|W|NW|NNE|ENE|ESE|SSE|SSW|WSW|WNW|NNW|Variable) winds?"#)?.first
    }

    var gusts: Int? { firstMatch(#"[Gg]usts up to (\d+) kt"#)?.first.flatMap(Int.init) }

    var seasRange: ClosedRange<Int>? {
        if let m = firstMatch(#"Seas (\d+) to (\d+) ft"#), m.count == 2, let a = Int(m[0]), let b = Int(m[1]) { return a...max(a, b) }
        if let m = firstMatch(#"Seas (?:around )?(\d+) ft"#), let a = m.first.flatMap(Int.init) { return 0...a }
        if text.contains("Seas 1 ft or less") { return 0...1 }
        return nil
    }

    var waveDetail: String? {
        firstMatch(#"Wave Detail: ([^.]+)"#)?.first
    }

    var chips: [String] {
        var out: [String] = []
        if let r = windRange {
            out.append([windDirection, r.lowerBound == 0 ? "up to \(r.upperBound) kt" : "\(r.lowerBound)–\(r.upperBound) kt"]
                .compactMap { $0 }.joined(separator: " "))
        }
        if let g = gusts { out.append("Gusts \(g) kt") }
        if let s = seasRange { out.append(s.lowerBound == 0 ? "Seas \(s.upperBound) ft or less" : "Seas \(s.lowerBound)–\(s.upperBound) ft") }
        if let w = waveDetail { out.append(w) }
        let lower = text.lowercased()
        if lower.contains("fog") { out.append("Fog") }
        if lower.contains("tstm") || lower.contains("thunder") { out.append("Thunderstorms") }
        if lower.contains("rain") || lower.contains("showers") { out.append("Rain") }
        return out
    }

    /// What this period means for a sea kayak.
    var kayakRead: String {
        let wind = max(windRange?.upperBound ?? 0, gusts ?? 0)
        let seas = seasRange?.upperBound ?? 0
        var read: String
        if wind >= 20 || seas >= 4 { read = "Rough: sheltered water only, experienced paddlers." }
        else if wind >= 15 || seas >= 3 { read = "Choppy in open water: stick to sheltered routes." }
        else if wind >= 10 { read = "Breezy: plan open crossings for the calmer hours." }
        else { read = "Good for most paddling." }
        if text.lowercased().contains("fog") { read += " Watch for fog." }
        return read
    }

    var isRough: Bool { max(windRange?.upperBound ?? 0, gusts ?? 0) >= 15 || (seasRange?.upperBound ?? 0) >= 3 }

    private func firstMatch(_ pattern: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<m.numberOfRanges).compactMap { Range(m.range(at: $0), in: text).map { String(text[$0]) } }
    }
}

/// One zone's part of the NWS Coastal Waters Forecast.
struct ZoneForecast {
    let raw: String
    let advisories: [String]
    let periods: [MarinePeriod]
}

enum CWFParser {
    /// The synopsis that opens the product, if any.
    static func synopsis(_ product: String) -> String? {
        segments(product).first { $0.uppercased().contains("SYNOPSIS") }?
            .components(separatedBy: "\n").drop { !$0.uppercased().contains("SYNOPSIS") }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The segment for `zone` (e.g. ANZ152), parsed into advisories and periods.
    static func zone(_ zone: MarineZone, in product: String) -> ZoneForecast? {
        guard let seg = segments(product).first(where: { covers($0, zone) }) else { return nil }
        let lines = seg.components(separatedBy: "\n")
        var advisories: [String] = [], periods: [MarinePeriod] = []
        var advisory: String?, periodName: String?, periodText = ""

        func closePeriod() {
            if let periodName { periods.append(MarinePeriod(name: periodName, text: periodText.trimmingCharacters(in: .whitespaces))) }
            periodName = nil; periodText = ""
        }

        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let current = advisory {
                advisory = current + " " + line
                if line.hasSuffix("...") {
                    advisories.append(advisory!.trimmingCharacters(in: CharacterSet(charactersIn: ". ")))
                    advisory = nil
                }
            } else if line.hasPrefix("...") {
                if line.count > 6, line.hasSuffix("...") {
                    advisories.append(line.trimmingCharacters(in: CharacterSet(charactersIn: ". ")))
                } else { advisory = line }
            } else if line.hasPrefix("."), let range = line.range(of: "...") {
                closePeriod()
                periodName = String(line[line.index(after: line.startIndex)..<range.lowerBound])
                periodText = String(line[range.upperBound...])
            } else if periodName != nil, !line.isEmpty {
                periodText += " " + line
            }
        }
        closePeriod()
        return ZoneForecast(raw: seg.trimmingCharacters(in: .whitespacesAndNewlines),
                            advisories: advisories.map { a in
                                let lower = a.lowercased()
                                return lower.prefix(1).uppercased() + lower.dropFirst()
                            }, periods: periods)
    }

    private static func segments(_ product: String) -> [String] {
        product.replacingOccurrences(of: "\r", with: "").components(separatedBy: "$$")
    }

    /// Does a segment's header ("ANZ150>152-154-191515-") include the zone?
    private static func covers(_ segment: String, _ zone: MarineZone) -> Bool {
        guard let header = segment.components(separatedBy: "\n").first(where: { $0.hasPrefix("ANZ") }) else { return false }
        var parts = header.split(separator: "-").map(String.init)
        if let last = parts.last, last.count == 6, Int(last) != nil { parts.removeLast() } // issue time
        for part in parts {
            let digits = part.hasPrefix("ANZ") ? String(part.dropFirst(3)) : part
            let ends = digits.split(separator: ">").compactMap { Int($0) }
            if ends.count == 2, (ends[0]...ends[1]).contains(zone.number) { return true }
            if ends.count == 1, ends[0] == zone.number { return true }
        }
        return false
    }
}

/// Daily maximum wind, gust and wave height measured at an NDBC buoy.
struct BuoyDay: Codable, Hashable {
    let day: Date
    let windKnots: Double?
    let gustKnots: Double?
    let wavesFeet: Double?
}

enum NDBC {
    /// Portland buoy, the nearest NDBC station with wind and waves to the midcoast.
    static let station = "44007"

    /// Parses NDBC realtime2 standard meteorological data into per-day maxima (local days).
    static func dailyMaxima(_ text: String) -> [BuoyDay] {
        var byDay: [Date: (w: Double?, g: Double?, h: Double?)] = [:]
        let cal = Calendar.current
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            let f = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard f.count >= 9, let y = Int(f[0]), let mo = Int(f[1]), let d = Int(f[2]), let h = Int(f[3]), let mi = Int(f[4]),
                  let time = utc.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi)) else { continue }
            let day = cal.startOfDay(for: time)
            let wind = Double(f[6]).map { $0 * 1.94384 }
            let gust = Double(f[7]).map { $0 * 1.94384 }
            let wave = Double(f[8]).map { $0 * 3.28084 }
            var cur = byDay[day] ?? (nil, nil, nil)
            cur.w = [cur.w, wind].compactMap { $0 }.max()
            cur.g = [cur.g, gust].compactMap { $0 }.max()
            cur.h = [cur.h, wave].compactMap { $0 }.max()
            byDay[day] = cur
        }
        return byDay.map { BuoyDay(day: $0.key, windKnots: $0.value.w, gustKnots: $0.value.g, wavesFeet: $0.value.h) }
            .sorted { $0.day > $1.day }
    }
}

/// A Coastal Waters Forecast as issued, kept so past days can be compared with what happened.
struct MarineIssue: Codable, Hashable {
    let issued: Date
    let text: String
}
