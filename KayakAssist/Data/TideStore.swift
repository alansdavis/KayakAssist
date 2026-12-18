import Foundation
import Observation

/// A NOAA tide prediction station.
struct TideStation: Identifiable, Hashable {
    let id: String
    let name: String
    let position: LatLon
}

/// A NOAA tidal current prediction station.
struct CurrentStation: Identifiable, Hashable {
    let id: String
    let name: String
    let position: LatLon
}

/// A high or low tide.
struct TideEvent: Codable, Hashable {
    let time: Date
    let feet: Double
    let isHigh: Bool
}

/// Max flood, max ebb or slack water.
struct CurrentEvent: Codable, Hashable {
    enum Kind: String, Codable { case flood, ebb, slack }
    let time: Date
    let kind: Kind
    /// Knots, + flood / − ebb.
    let knots: Double
    let floodDirection: Double
    let ebbDirection: Double
}

/// NOAA tide and current predictions for midcoast Maine, downloaded on Wi-Fi and kept
/// on the phone (predictions are calculated in advance, so they work offline for months).
@Observable
final class TideStore {
    /// Midcoast stations, from NOAA CO-OPS (tidesandcurrents.noaa.gov).
    static let tideStations: [TideStation] = [
        .init(id: "8416381", name: "Muscongus Harbor", position: .init(lat: 43.9667, lon: -69.4417)),
        .init(id: "8416141", name: "Friendship Harbor", position: .init(lat: 43.9700, lon: -69.3417)),
        .init(id: "8415933", name: "Port Clyde", position: .init(lat: 43.9250, lon: -69.2600)),
        .init(id: "8416501", name: "New Harbor", position: .init(lat: 43.8750, lon: -69.4917)),
        .init(id: "8416232", name: "Jones Neck", position: .init(lat: 44.0150, lon: -69.3800)),
        .init(id: "8416224", name: "Waldoboro", position: .init(lat: 44.0933, lon: -69.3767)),
        .init(id: "8415809", name: "Tenants Harbor", position: .init(lat: 43.9650, lon: -69.2167)),
        .init(id: "8416828", name: "Boothbay Harbor", position: .init(lat: 43.8500, lon: -69.6283)),
        .init(id: "8415490", name: "Rockland", position: .init(lat: 44.1050, lon: -69.1017)),
    ]

    /// Current stations nearest the midcoast. Muscongus Sound itself is listed by NOAA as
    /// weak and variable, so it has no predictions.
    static let currentStations: [CurrentStation] = [
        .init(id: "ACT0576", name: "Damariscotta River, off Cavis Point", position: .init(lat: 43.8750, lon: -69.5833)),
        .init(id: "ACT0581", name: "Sheepscot River, off Barter Island", position: .init(lat: 43.9000, lon: -69.6917)),
        .init(id: "ACT0421", name: "Fisherman Island Passage", position: .init(lat: 44.0520, lon: -69.0450)),
        .init(id: "ACT0436", name: "Sheep Island", position: .init(lat: 44.0647, lon: -69.0578)),
        .init(id: "ACT0466", name: "Rockland Harbor Breakwater", position: .init(lat: 44.1022, lon: -69.0778)),
    ]

    private(set) var tides: [String: [TideEvent]] = [:]
    private(set) var currents: [String: [CurrentEvent]] = [:]
    private(set) var lastSync: Date? = UserDefaults.standard.object(forKey: "tidesLastSync") as? Date
    private(set) var isSyncing = false
    private(set) var lastError: String?

    init() { loadCache() }

    // MARK: - Questions

    static func nearestTideStation(to p: LatLon) -> TideStation {
        tideStations.min { Nav.nm($0.position, p) < Nav.nm($1.position, p) } ?? tideStations[0]
    }

    /// Tide height at `date`, from the highs and lows (cosine between them, as tide tables do).
    func height(at station: String, _ date: Date) -> Double? {
        guard let events = tides[station], let i = events.firstIndex(where: { $0.time > date }), i > 0 else { return nil }
        let a = events[i - 1], b = events[i]
        let f = date.timeIntervalSince(a.time) / b.time.timeIntervalSince(a.time)
        return a.feet + (b.feet - a.feet) * (1 - cos(.pi * f)) / 2
    }

    func isRising(at station: String, _ date: Date) -> Bool? {
        guard let next = tides[station]?.first(where: { $0.time > date }) else { return nil }
        return next.isHigh
    }

    func tideEvents(at station: String, on day: Date) -> [TideEvent] {
        let range = Calendar.current.dateInterval(of: .day, for: day)
        return (tides[station] ?? []).filter { range?.contains($0.time) ?? false }
    }

    /// Current at `date`: knots (+ flood / − ebb) and the direction it's flowing toward.
    func current(at station: String, _ date: Date) -> (knots: Double, toward: Double)? {
        guard let events = currents[station], let i = events.firstIndex(where: { $0.time > date }), i > 0 else { return nil }
        let a = events[i - 1], b = events[i]
        let f = date.timeIntervalSince(a.time) / b.time.timeIntervalSince(a.time)
        let knots = a.knots + (b.knots - a.knots) * (1 - cos(.pi * f)) / 2
        return (knots, knots >= 0 ? a.floodDirection : a.ebbDirection)
    }

    func currentEvents(at station: String, on day: Date) -> [CurrentEvent] {
        let range = Calendar.current.dateInterval(of: .day, for: day)
        return (currents[station] ?? []).filter { range?.contains($0.time) ?? false }
    }

    // MARK: - Download

    /// Download if there's nothing yet or it's over two weeks old.
    @MainActor
    func syncIfNeeded() async {
        if let lastSync, Date().timeIntervalSince(lastSync) < 14 * 86400, !tides.isEmpty { return }
        await sync()
    }

    /// Tides for a year ahead, currents for six months ahead.
    @MainActor
    func sync() async {
        guard !isSyncing else { return }
        isSyncing = true
        lastError = nil
        defer { isSyncing = false }
        let start = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-86400)
        do {
            for station in Self.tideStations {
                tides[station.id] = try await Self.fetchTides(station.id, from: start, days: 366)
            }
            for station in Self.currentStations {
                var all: [CurrentEvent] = []
                for chunk in 0..<6 {
                    all += try await Self.fetchCurrents(station.id, from: start.addingTimeInterval(Double(chunk) * 31 * 86400), days: 31)
                }
                currents[station.id] = all
            }
            lastSync = Date()
            UserDefaults.standard.set(lastSync, forKey: "tidesLastSync")
            saveCache()
        } catch {
            lastError = "Couldn't download tides: \(error.localizedDescription)"
        }
    }

    private static let api = "https://api.tidesandcurrents.noaa.gov/api/prod/datagetter"

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    private static let timeFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    private static func url(_ params: [String: String]) -> URL {
        var c = URLComponents(string: api)!
        c.queryItems = (params.merging(["units": "english", "time_zone": "gmt", "format": "json",
                                         "application": "KayakAssist"]) { a, _ in a })
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        return c.url!
    }

    private static func fetchTides(_ id: String, from: Date, days: Int) async throws -> [TideEvent] {
        struct Response: Decodable { struct P: Decodable { let t: String; let v: String; let type: String }; let predictions: [P] }
        let u = url(["product": "predictions", "station": id, "datum": "MLLW", "interval": "hilo",
                     "begin_date": dayFormat.string(from: from),
                     "end_date": dayFormat.string(from: from.addingTimeInterval(Double(days) * 86400))])
        let (data, _) = try await URLSession.shared.data(from: u)
        return try JSONDecoder().decode(Response.self, from: data).predictions.compactMap { p in
            guard let time = timeFormat.date(from: p.t), let feet = Double(p.v) else { return nil }
            return TideEvent(time: time, feet: feet, isHigh: p.type == "H")
        }
    }

    private static func fetchCurrents(_ id: String, from: Date, days: Int) async throws -> [CurrentEvent] {
        struct Response: Decodable {
            struct CP: Decodable {
                let kind: String, time: String, velocity: Double, floodDir: Double, ebbDir: Double
                enum CodingKeys: String, CodingKey {
                    case kind = "Type", time = "Time", velocity = "Velocity_Major"
                    case floodDir = "meanFloodDir", ebbDir = "meanEbbDir"
                }
            }
            struct Wrapper: Decodable { let cp: [CP] }
            let current_predictions: Wrapper
        }
        let u = url(["product": "currents_predictions", "station": id, "interval": "MAX_SLACK",
                     "begin_date": dayFormat.string(from: from),
                     "end_date": dayFormat.string(from: from.addingTimeInterval(Double(days) * 86400))])
        let (data, _) = try await URLSession.shared.data(from: u)
        return try JSONDecoder().decode(Response.self, from: data).current_predictions.cp.compactMap { c in
            guard let time = timeFormat.date(from: c.time) else { return nil }
            return CurrentEvent(time: time, kind: CurrentEvent.Kind(rawValue: c.kind) ?? .slack,
                                knots: c.velocity, floodDirection: c.floodDir, ebbDirection: c.ebbDir)
        }
    }

    // MARK: - Cache

    private struct Cache: Codable { var tides: [String: [TideEvent]]; var currents: [String: [CurrentEvent]] }

    private var cacheURL: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                     appropriateFor: nil, create: true)
            .appendingPathComponent("tides-currents.json")
    }

    private func saveCache() {
        guard let cacheURL else { return }
        try? JSONEncoder().encode(Cache(tides: tides, currents: currents)).write(to: cacheURL, options: .atomic)
    }

    private func loadCache() {
        guard let cacheURL, let data = try? Data(contentsOf: cacheURL),
              let cache = try? JSONDecoder().decode(Cache.self, from: data) else { return }
        tides = cache.tides
        currents = cache.currents
    }
}
