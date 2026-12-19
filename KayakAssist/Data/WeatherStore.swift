import Foundation
import Observation

/// Conditions at one place and hour.
struct WeatherSummary {
    var windKnots: Double?
    var gustKnots: Double?
    /// Direction the wind comes from, degrees true.
    var windFrom: Double?
    var rainChance: Double?
    var thunderChance: Double?
    var visibilityNM: Double?
    var airF: Double?
    var waterF: Double?

    var hasFog: Bool { (visibilityNM ?? 99) < 1 }
}

/// One NWS forecast grid area: hourly series for the parts of the weather we use.
struct WeatherCell: Codable {
    var center: LatLon
    /// Half the size of the shaded square, degrees.
    var halfLat: Double
    var halfLon: Double
    /// Hour (seconds since 1970) → value, already in knots / % / nm / °F / degrees.
    var wind: [Int: Double] = [:]
    var gust: [Int: Double] = [:]
    var windFrom: [Int: Double] = [:]
    var rain: [Int: Double] = [:]
    var thunder: [Int: Double] = [:]
    var visibility: [Int: Double] = [:]
    var air: [Int: Double] = [:]

    var ring: [LatLon] {
        [LatLon(lat: center.lat - halfLat, lon: center.lon - halfLon), LatLon(lat: center.lat - halfLat, lon: center.lon + halfLon),
         LatLon(lat: center.lat + halfLat, lon: center.lon + halfLon), LatLon(lat: center.lat + halfLat, lon: center.lon - halfLon)]
    }

    func summary(at date: Date) -> WeatherSummary {
        let h = WeatherStore.hourKey(date)
        return WeatherSummary(windKnots: wind[h], gustKnots: gust[h], windFrom: windFrom[h], rainChance: rain[h],
                              thunderChance: thunder[h], visibilityNM: visibility[h], airF: air[h])
    }
}

/// NWS hourly forecast for midcoast Maine on a grid, the NWS coastal waters forecast text,
/// and the latest water temperature. Downloaded when online and kept for offline use.
@Observable
final class WeatherStore {
    /// The forecast covers about Pemaquid to Port Clyde, sampled on a 6 × 5 grid.
    static let area = (south: 43.84, north: 44.06, west: -69.58, east: -69.18)
    static let rows = 5, cols = 6

    private(set) var cells: [WeatherCell] = []
    private(set) var waterF: Double?
    /// The latest NWS Coastal Waters Forecast for the Gray, ME office (covers ANZ150–153).
    private(set) var marineText: String?
    private(set) var marineIssued: Date?
    /// Forecasts as issued over the last week, to compare with what the buoy measured.
    private(set) var marineHistory: [MarineIssue] = []
    /// Daily maxima at NDBC buoy 44007, newest first.
    private(set) var buoyDays: [BuoyDay] = []
    private(set) var lastSync: Date? = UserDefaults.standard.object(forKey: "weatherLastSync") as? Date
    private(set) var isSyncing = false
    private(set) var lastError: String?

    init() { loadCache() }

    static func hourKey(_ date: Date) -> Int { Int(date.timeIntervalSince1970 / 3600) * 3600 }

    // MARK: - Questions

    func nearestCell(to p: LatLon) -> WeatherCell? {
        cells.min { Nav.nm($0.center, p) < Nav.nm($1.center, p) }
    }

    func summary(near p: LatLon, at date: Date) -> WeatherSummary? {
        guard var s = nearestCell(to: p)?.summary(at: date) else { return nil }
        s.waterF = waterF
        return s
    }

    /// One wind arrow per grid area, pointing the way the wind blows.
    func windArrows(at date: Date) -> [MapArrow] {
        cells.compactMap { c in
            let s = c.summary(at: date)
            guard let kt = s.windKnots, let from = s.windFrom, kt >= 1 else { return nil }
            return MapArrow(at: c.center, toward: (from + 180).truncatingRemainder(dividingBy: 360), knots: kt, kind: .wind)
        }
    }

    /// Shaded squares where there's fog (visibility under 1 nm), rain (30 %+) or thunderstorms (10 %+).
    func shades(at date: Date) -> [MapShade] {
        cells.flatMap { c -> [MapShade] in
            let s = c.summary(at: date)
            var out: [MapShade] = []
            if let v = s.visibilityNM, v < 1 { out.append(MapShade(kind: .fog, ring: c.ring, intensity: 1 - v)) }
            if let r = s.rainChance, r >= 30 { out.append(MapShade(kind: .rain, ring: c.ring, intensity: r / 100)) }
            if let t = s.thunderChance, t >= 10 { out.append(MapShade(kind: .storm, ring: c.ring, intensity: min(1, t / 50))) }
            return out
        }
    }

    // MARK: - Download

    /// Forecasts change through the day: refresh when online and over an hour old.
    @MainActor
    func syncIfNeeded() async {
        if let lastSync, Date().timeIntervalSince(lastSync) < 3600, !cells.isEmpty { return }
        await sync()
    }

    @MainActor
    func sync() async {
        guard !isSyncing else { return }
        isSyncing = true
        lastError = nil
        defer { isSyncing = false }
        do {
            let grid = try await Self.fetchGrid()
            guard !grid.isEmpty else { throw URLError(.cannotLoadFromNetwork) }
            cells = grid
            if let marine = try? await Self.fetchMarineText() {
                marineText = marine.text
                marineIssued = marine.issued
                if let issued = marine.issued, !marineHistory.contains(where: { $0.issued == issued }) {
                    marineHistory.append(MarineIssue(issued: issued, text: marine.text))
                    let weekAgo = Date().addingTimeInterval(-8 * 86400)
                    marineHistory = marineHistory.filter { $0.issued > weekAgo }.sorted { $0.issued < $1.issued }
                }
            }
            // Also keep the first forecast issued on each of the last three days.
            if let past = try? await Self.fetchPastMarine(skipping: Set(marineHistory.map(\.issued))) {
                let weekAgo = Date().addingTimeInterval(-8 * 86400)
                marineHistory = (marineHistory + past).filter { $0.issued > weekAgo }.sorted { $0.issued < $1.issued }
            }
            if let buoy = try? await Self.fetchBuoy() { buoyDays = buoy }
            if let water = try? await Self.fetchWaterTemp() { waterF = water }
            lastSync = Date()
            UserDefaults.standard.set(lastSync, forKey: "weatherLastSync")
            saveCache()
        } catch {
            lastError = "Couldn't download the forecast: \(error.localizedDescription)"
        }
    }

    private static func get(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        // NWS requires a User-Agent that identifies the app.
        request.setValue("KayakAssist/0.1 (iOS sea kayak navigation)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/geo+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private static func fetchGrid() async throws -> [WeatherCell] {
        let a = area
        let dLat = (a.north - a.south) / Double(rows), dLon = (a.east - a.west) / Double(cols)
        var byGrid: [String: WeatherCell] = [:]
        var order: [String] = []
        for r in 0..<rows {
            for c in 0..<cols {
                let center = LatLon(lat: a.south + dLat * (Double(r) + 0.5), lon: a.west + dLon * (Double(c) + 0.5))
                let pointURL = URL(string: String(format: "https://api.weather.gov/points/%.4f,%.4f", center.lat, center.lon))!
                guard let pointData = try? await get(pointURL),
                      let point = try? JSONSerialization.jsonObject(with: pointData) as? [String: Any],
                      let props = point["properties"] as? [String: Any],
                      let gridURL = (props["forecastGridData"] as? String).flatMap(URL.init(string:)) else { continue }
                let key = gridURL.absoluteString
                // Several samples can fall in the same NWS grid square: fetch it once, shade each sample.
                if let known = byGrid[key] {
                    var copy = known
                    copy.center = center
                    byGrid["\(key)#\(r),\(c)"] = copy
                    order.append("\(key)#\(r),\(c)")
                    continue
                }
                var cell = WeatherCell(center: center, halfLat: dLat / 2, halfLon: dLon / 2)
                if let gridData = try? await get(gridURL),
                   let grid = try? JSONSerialization.jsonObject(with: gridData) as? [String: Any],
                   let p = grid["properties"] as? [String: Any] {
                    cell.wind = series(p["windSpeed"], convert: toKnots)
                    cell.gust = series(p["windGust"], convert: toKnots)
                    cell.windFrom = series(p["windDirection"]) { v, _ in v }
                    cell.rain = series(p["probabilityOfPrecipitation"]) { v, _ in v }
                    cell.thunder = series(p["probabilityOfThunder"]) { v, _ in v }
                    cell.visibility = series(p["visibility"], convert: toNM)
                    cell.air = series(p["temperature"], convert: toF)
                }
                byGrid[key] = cell
                order.append(key)
            }
        }
        return order.compactMap { byGrid[$0] }
    }

    // MARK: - NWS time series ("2026-12-18T15:00:00+00:00/PT3H" → every hour it covers)

    private static func series(_ raw: Any?, convert: (Double, String) -> Double) -> [Int: Double] {
        guard let dict = raw as? [String: Any], let values = dict["values"] as? [[String: Any]] else { return [:] }
        let uom = dict["uom"] as? String ?? ""
        var out: [Int: Double] = [:]
        for v in values {
            guard let valid = v["validTime"] as? String, let value = v["value"] as? Double else { continue }
            let parts = valid.split(separator: "/")
            guard parts.count == 2, let start = iso.date(from: String(parts[0])) else { continue }
            let hours = max(1, durationHours(String(parts[1])))
            for h in 0..<hours {
                out[hourKey(start.addingTimeInterval(Double(h) * 3600))] = convert(value, uom)
            }
        }
        return out
    }

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// "PT1H", "PT12H", "P1DT6H" → hours.
    static func durationHours(_ s: String) -> Int {
        var hours = 0, number = "", inTime = false
        for ch in s {
            if ch == "T" { inTime = true; continue }
            if ch.isNumber { number.append(ch); continue }
            let n = Int(number) ?? 0
            number = ""
            switch ch {
            case "D": hours += n * 24
            case "H" where inTime: hours += n
            default: break
            }
        }
        return hours
    }

    private static func toKnots(_ v: Double, _ uom: String) -> Double {
        if uom.contains("km_h") { return v / 1.852 }
        if uom.contains("m_s") { return v * 1.94384 }
        return v
    }

    private static func toNM(_ v: Double, _ uom: String) -> Double {
        uom.hasSuffix(":km") ? v / 1.852 : v / 1852
    }

    private static func toF(_ v: Double, _ uom: String) -> Double {
        uom.contains("degC") ? v * 9 / 5 + 32 : v
    }

    // MARK: - Marine forecast text and water temperature

    private static func fetchMarineText() async throws -> (text: String, issued: Date?) {
        let listURL = URL(string: "https://api.weather.gov/products/types/CWF/locations/GYX")!
        let listData = try await get(listURL)
        guard let list = try JSONSerialization.jsonObject(with: listData) as? [String: Any],
              let graph = list["@graph"] as? [[String: Any]], let first = graph.first,
              let id = first["id"] as? String else { throw URLError(.cannotParseResponse) }
        let productURL = URL(string: "https://api.weather.gov/products/\(id)")!
        let productData = try await get(productURL)
        guard let product = try JSONSerialization.jsonObject(with: productData) as? [String: Any],
              let text = product["productText"] as? String else { throw URLError(.cannotParseResponse) }
        return (text, (product["issuanceTime"] as? String).flatMap { iso.date(from: $0) })
    }

    private static func fetchPastMarine(skipping known: Set<Date>) async throws -> [MarineIssue] {
        let listURL = URL(string: "https://api.weather.gov/products/types/CWF/locations/GYX")!
        let listData = try await get(listURL)
        guard let list = try JSONSerialization.jsonObject(with: listData) as? [String: Any],
              let graph = list["@graph"] as? [[String: Any]] else { return [] }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var picks: [(id: String, issued: Date)] = []
        for back in 1...3 {
            guard let day = cal.date(byAdding: .day, value: -back, to: today) else { continue }
            let onDay = graph.compactMap { item -> (id: String, issued: Date)? in
                guard let id = item["id"] as? String, let t = (item["issuanceTime"] as? String).flatMap({ iso.date(from: $0) }),
                      cal.isDate(t, inSameDayAs: day) else { return nil }
                return (id, t)
            }
            if let earliest = onDay.min(by: { $0.issued < $1.issued }), !known.contains(earliest.issued) { picks.append(earliest) }
        }
        var out: [MarineIssue] = []
        for pick in picks {
            let data = try await get(URL(string: "https://api.weather.gov/products/\(pick.id)")!)
            if let product = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let text = product["productText"] as? String {
                out.append(MarineIssue(issued: pick.issued, text: text))
            }
        }
        return out
    }

    private static func fetchBuoy() async throws -> [BuoyDay] {
        let url = URL(string: "https://www.ndbc.noaa.gov/data/realtime2/\(NDBC.station).txt")!
        let data = try await get(url)
        return NDBC.dailyMaxima(String(decoding: data, as: UTF8.self))
    }

    /// Latest water temperature at NOAA's Rockland station.
    private static func fetchWaterTemp() async throws -> Double? {
        let url = URL(string: "https://api.tidesandcurrents.noaa.gov/api/prod/datagetter?product=water_temperature&station=8415490&date=latest&units=english&time_zone=gmt&format=json&application=KayakAssist")!
        struct R: Decodable { struct D: Decodable { let v: String }; let data: [D]? }
        let data = try await get(url)
        let r = try JSONDecoder().decode(R.self, from: data)
        return r.data?.last.flatMap { Double($0.v) }
    }

    // MARK: - Cache

    private struct Cache: Codable {
        var cells: [WeatherCell]; var waterF: Double?; var marineText: String?; var marineIssued: Date?
        var marineHistory: [MarineIssue]?; var buoyDays: [BuoyDay]?
    }

    private var cacheURL: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                     appropriateFor: nil, create: true)
            .appendingPathComponent("weather.json")
    }

    private func saveCache() {
        guard let cacheURL else { return }
        let cache = Cache(cells: cells, waterF: waterF, marineText: marineText, marineIssued: marineIssued,
                          marineHistory: marineHistory, buoyDays: buoyDays)
        try? JSONEncoder().encode(cache).write(to: cacheURL, options: .atomic)
    }

    private func loadCache() {
        guard let cacheURL, let data = try? Data(contentsOf: cacheURL),
              let cache = try? JSONDecoder().decode(Cache.self, from: data) else { return }
        cells = cache.cells
        waterF = cache.waterF
        marineText = cache.marineText
        marineIssued = cache.marineIssued
        marineHistory = cache.marineHistory ?? []
        buoyDays = cache.buoyDays ?? []
    }
}
