import Foundation
import Observation

/// Forecast models offered for the map layers (via Open-Meteo).
enum ForecastModel: String, CaseIterable, Identifiable, Codable {
    case best = "best_match"
    case hrrr = "gfs_hrrr"
    case nbm = "ncep_nbm_conus"
    case ecmwf = "ecmwf_ifs"
    case gfs = "gfs_seamless"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .best: "Best"
        case .hrrr: "HRRR 3 km"
        case .nbm: "NBM 2.5 km"
        case .ecmwf: "ECMWF 9 km"
        case .gfs: "GFS 13 km"
        }
    }
}

/// The quantities drawn as coloured map layers.
enum FieldKind: String, CaseIterable, Codable {
    case wind, gust, windDir, rain, cloud, visibility, air, waves, waveDir, seaTemp
}

/// Gridded forecast for midcoast Maine: values on a lat/lon grid for each hour.
struct FieldData: Codable {
    var model: ForecastModel
    var lats: [Double]          // south → north
    var lons: [Double]          // west → east
    var times: [Date]
    /// kind → flat [time][row][col]; NaN where there's no value (e.g. waves over land).
    var values: [FieldKind: [Float]]
    var downloaded: Date

    var rows: Int { lats.count }
    var cols: Int { lons.count }

    func contains(_ p: LatLon) -> Bool {
        guard let s = lats.first, let n = lats.last, let w = lons.first, let e = lons.last else { return false }
        return p.lat >= s && p.lat <= n && p.lon >= w && p.lon <= e
    }

    /// Value at a point and time: bilinear between grid points, linear between hours.
    func value(_ kind: FieldKind, at p: LatLon, time: Date) -> Double? {
        guard let flat = values[kind], contains(p), times.count > 0 else { return nil }
        let (t0, t1, ft) = timeIndices(time)
        let a = spatial(flat, t0, p), b = spatial(flat, t1, p)
        switch (a, b) {
        case let (a?, b?): return a + (b - a) * ft
        case let (a?, nil): return a
        case let (nil, b?): return b
        default: return nil
        }
    }

    /// Wind (or waves) as a vector: knots east and north, direction the flow goes toward.
    func flow(speed: FieldKind, from dirKind: FieldKind, at p: LatLon, time: Date) -> (east: Double, north: Double)? {
        guard let s = value(speed, at: p, time: time), let d = value(dirKind, at: p, time: time) else { return nil }
        let toward = (d + 180) * .pi / 180
        return (s * sin(toward), s * cos(toward))
    }

    private func timeIndices(_ time: Date) -> (Int, Int, Double) {
        guard let first = times.first, times.count > 1 else { return (0, 0, 0) }
        let step = times[1].timeIntervalSince(first)
        let x = max(0, min(Double(times.count - 1), time.timeIntervalSince(first) / step))
        let i = Int(x.rounded(.down))
        return (i, min(i + 1, times.count - 1), x - Double(i))
    }

    private func spatial(_ flat: [Float], _ t: Int, _ p: LatLon) -> Double? {
        let fy = (p.lat - lats[0]) / (lats[rows - 1] - lats[0]) * Double(rows - 1)
        let fx = (p.lon - lons[0]) / (lons[cols - 1] - lons[0]) * Double(cols - 1)
        let r0 = max(0, min(rows - 1, Int(fy))), c0 = max(0, min(cols - 1, Int(fx)))
        let r1 = min(rows - 1, r0 + 1), c1 = min(cols - 1, c0 + 1)
        let dy = fy - Double(r0), dx = fx - Double(c0)
        let base = t * rows * cols
        let corners = [(r0, c0, (1 - dy) * (1 - dx)), (r0, c1, (1 - dy) * dx), (r1, c0, dy * (1 - dx)), (r1, c1, dy * dx)]
        var sum = 0.0, weight = 0.0
        for (r, c, w) in corners where w > 0 {
            let v = flat[base + r * cols + c]
            if !v.isNaN { sum += Double(v) * w; weight += w }
        }
        return weight > 0.2 ? sum / weight : nil
    }
}

/// The detailed midcoast grid on top of a coarser Gulf of Maine grid: values come from the
/// detailed one where it covers, otherwise the regional one.
struct FieldSet {
    let local: FieldData?
    let regional: FieldData?

    var model: ForecastModel { (local ?? regional)!.model }
    var downloaded: Date { [local?.downloaded, regional?.downloaded].compactMap { $0 }.min() ?? .distantPast }

    func contains(_ p: LatLon) -> Bool { (local?.contains(p) ?? false) || (regional?.contains(p) ?? false) }

    func value(_ kind: FieldKind, at p: LatLon, time: Date) -> Double? {
        local?.value(kind, at: p, time: time) ?? regional?.value(kind, at: p, time: time)
    }

    func flow(speed: FieldKind, from dir: FieldKind, at p: LatLon, time: Date) -> (east: Double, north: Double)? {
        local?.flow(speed: speed, from: dir, at: p, time: time) ?? regional?.flow(speed: speed, from: dir, at: p, time: time)
    }
}

/// Downloads the gridded forecast (Open-Meteo weather + marine APIs) and keeps it for offline use.
@Observable
final class FieldStore {
    /// An area of forecast grid points.
    struct Area {
        let south: Double, north: Double, west: Double, east: Double
        let rows: Int, cols: Int
    }

    /// Pemaquid to Penobscot Bay and offshore; about 7 km between grid points.
    static let local = Area(south: 43.55, north: 44.40, west: -70.25, east: -68.55, rows: 12, cols: 20)
    /// Cape Cod to the Bay of Fundy, about 25 km between points, so the map is coloured when zoomed out.
    static let regional = Area(south: 41.6, north: 45.4, west: -71.4, east: -65.8, rows: 13, cols: 18)
    static let hours = 72
    /// Each grid point counts toward Open-Meteo's free daily allowance, so refresh at most every 3 hours.
    static let refreshEvery: TimeInterval = 3 * 3600

    /// Detailed midcoast grid.
    private(set) var data: FieldData?
    /// Coarse Gulf of Maine grid.
    private(set) var regional: FieldData?

    /// Both grids together, for drawing and readouts.
    var set: FieldSet? { data == nil && regional == nil ? nil : FieldSet(local: data, regional: regional) }
    private(set) var isSyncing = false
    private(set) var lastError: String?

    var model: ForecastModel = ForecastModel(rawValue: UserDefaults.standard.string(forKey: "fieldModel") ?? "") ?? .best {
        didSet {
            UserDefaults.standard.set(model.rawValue, forKey: "fieldModel")
            if model != oldValue { Task { await sync() } }
        }
    }

    init() { loadCache() }

    @MainActor
    func syncIfNeeded() async {
        if let data, data.model == model, Date().timeIntervalSince(data.downloaded) < Self.refreshEvery { return }
        await sync()
    }

    @MainActor
    func sync() async {
        guard !isSyncing else { return }
        isSyncing = true
        lastError = nil
        defer { isSyncing = false }
        do {
            data = try await Self.download(Self.local, model: model)
            regional = try? await Self.download(Self.regional, model: model)
            saveCache()
        } catch {
            lastError = "Couldn't download the forecast map: \(error.localizedDescription)"
        }
    }

    private static func download(_ area: Area, model: ForecastModel) async throws -> FieldData {
        let lats = (0..<area.rows).map { area.south + (area.north - area.south) * Double($0) / Double(area.rows - 1) }
        let lons = (0..<area.cols).map { area.west + (area.east - area.west) * Double($0) / Double(area.cols - 1) }
        let points = lats.flatMap { lat in lons.map { LatLon(lat: lat, lon: $0) } }
        var weather: [[String: [Double?]]] = []
        var marine: [[String: [Double?]]] = []
        var times: [Date] = []
        var visibilityUnit = "m"
        for chunk in stride(from: 0, to: points.count, by: 60).map({ Array(points[$0..<min($0 + 60, points.count)]) }) {
            let w = try await fetch(base: "https://api.open-meteo.com/v1/forecast", points: chunk, extra: [
                "hourly": "wind_speed_10m,wind_direction_10m,wind_gusts_10m,precipitation,cloud_cover,visibility,temperature_2m",
                "wind_speed_unit": "kn", "temperature_unit": "fahrenheit", "precipitation_unit": "inch",
                "models": model.rawValue,
            ])
            weather += w.series
            if times.isEmpty { times = w.times }
            if let unit = w.units["visibility"] { visibilityUnit = unit }
            let m = (try? await fetch(base: "https://marine-api.open-meteo.com/v1/marine", points: chunk, extra: [
                "hourly": "wave_height,wave_direction,sea_surface_temperature",
                "length_unit": "imperial", "cell_selection": "sea",
            ]))?.series
            marine += m ?? Array(repeating: [:], count: chunk.count)
        }
        guard !times.isEmpty else { throw URLError(.cannotParseResponse) }

        let n = times.count
        func grid(_ series: [[String: [Double?]]], _ key: String, convert: (Double) -> Double = { $0 }) -> [Float] {
            var out = [Float](repeating: .nan, count: n * points.count)
            for (p, s) in series.enumerated() {
                guard let values = s[key] else { continue }
                for t in 0..<min(n, values.count) {
                    if let v = values[t] { out[t * points.count + p] = Float(convert(v)) }
                }
            }
            return out
        }
        return FieldData(
            model: model, lats: lats, lons: lons, times: times,
            values: [
                .wind: grid(weather, "wind_speed_10m"),
                .gust: grid(weather, "wind_gusts_10m"),
                .windDir: grid(weather, "wind_direction_10m"),
                .rain: grid(weather, "precipitation"),
                .cloud: grid(weather, "cloud_cover"),
                .visibility: grid(weather, "visibility") { visibilityUnit.contains("ft") ? $0 * 0.3048 / 1852 : $0 / 1852 },
                .air: grid(weather, "temperature_2m"),
                .waves: grid(marine, "wave_height"),
                .waveDir: grid(marine, "wave_direction"),
                .seaTemp: grid(marine, "sea_surface_temperature") { $0 * 9 / 5 + 32 },
            ],
            downloaded: Date())
    }

    private static let isoHour: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    /// One request for many points; returns each point's hourly series and the shared times.
    private static func fetch(base: String, points: [LatLon], extra: [String: String])
        async throws -> (series: [[String: [Double?]]], times: [Date], units: [String: String]) {
        var c = URLComponents(string: base)!
        var items = [
            URLQueryItem(name: "latitude", value: points.map { String(format: "%.4f", $0.lat) }.joined(separator: ",")),
            URLQueryItem(name: "longitude", value: points.map { String(format: "%.4f", $0.lon) }.joined(separator: ",")),
            URLQueryItem(name: "forecast_hours", value: String(hours)),
            URLQueryItem(name: "timezone", value: "GMT"),
        ]
        items += extra.map { URLQueryItem(name: $0.key, value: $0.value) }
        c.queryItems = items
        let (data, response) = try await URLSession.shared.data(from: c.url!)
        let json = try JSONSerialization.jsonObject(with: data)
        if let error = json as? [String: Any], error["error"] as? Bool == true {
            throw NSError(domain: "Open-Meteo", code: (response as? HTTPURLResponse)?.statusCode ?? 0,
                          userInfo: [NSLocalizedDescriptionKey: error["reason"] as? String ?? "error"])
        }
        let objects = (json as? [[String: Any]]) ?? ((json as? [String: Any]).map { [$0] } ?? [])
        var times: [Date] = []
        let units = (objects.first?["hourly_units"] as? [String: String]) ?? [:]
        let series: [[String: [Double?]]] = objects.map { obj in
            guard let hourly = obj["hourly"] as? [String: Any] else { return [:] }
            if times.isEmpty, let t = hourly["time"] as? [String] { times = t.compactMap { isoHour.date(from: $0) } }
            var out: [String: [Double?]] = [:]
            for (key, value) in hourly where key != "time" {
                if let arr = value as? [Any] { out[key] = arr.map { ($0 as? NSNumber)?.doubleValue } }
            }
            return out
        }
        return (series, times, units)
    }

    // MARK: Cache

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return d
    }()

    private var cacheURL: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("forecast-field-v2.json")
    }

    private struct Cache: Codable { var local: FieldData?; var regional: FieldData? }

    private func saveCache() {
        guard let cacheURL else { return }
        let encoder = JSONEncoder()
        encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        try? encoder.encode(Cache(local: data, regional: regional)).write(to: cacheURL, options: .atomic)
    }

    private func loadCache() {
        guard let cacheURL, let raw = try? Data(contentsOf: cacheURL),
              let saved = try? Self.decoder.decode(Cache.self, from: raw) else { return }
        data = saved.local
        regional = saved.regional
    }
}
