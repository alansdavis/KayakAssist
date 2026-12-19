import Foundation
import CoreLocation
import MapLibre
import Observation

/// Saved info for one downloaded chart area (kept in the offline pack's context).
struct ChartAreaInfo: Codable {
    var name: String
    var created: Date
    var updated: Date?
    /// Base map downloaded (raw value of MapStyle); nil for areas saved before map styles = NOAA chart.
    var mapStyle: String?

    var style: MapStyle { mapStyle.flatMap(MapStyle.init(rawValue:)) ?? .chart }
}

/// Downloaded chart areas: add, delete, update weekly on Wi-Fi, and resume
/// downloads that were interrupted.
@Observable
final class ChartAreaStore {
    static let minZoom = 8.0
    /// Zoom 16 so every detail setting has tiles offline up to zoom 15,
    /// and Standard/Simpler up to 16. Past that the chart enlarges zoom-16 tiles.
    static let maxZoom = 16.0
    static let updateInterval: TimeInterval = 7 * 24 * 3600
    /// Rough average size of one NOAA chart tile, for estimates only.
    static let estimatedBytesPerTile = 18_000

    struct Area: Identifiable {
        let pack: MLNOfflinePack
        var info: ChartAreaInfo
        var completed: UInt64 = 0
        var expected: UInt64 = 0
        var bytes: UInt64 = 0
        var state: MLNOfflinePackState = .unknown

        var id: ObjectIdentifier { ObjectIdentifier(pack) }
        var fraction: Double { expected == 0 ? 0 : Double(completed) / Double(expected) }
        var isComplete: Bool { state == .complete }
        var isDownloading: Bool { state == .active }
        var needsUpdate: Bool {
            guard isComplete, let updated = info.updated else { return false }
            return Date().timeIntervalSince(updated) > ChartAreaStore.updateInterval
        }
    }

    private(set) var areas: [Area] = []
    private(set) var lastError: String?

    var autoUpdateOnWiFi: Bool = UserDefaults.standard.object(forKey: "chartsAutoUpdate") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoUpdateOnWiFi, forKey: "chartsAutoUpdate") }
    }

    private let network: NetworkMonitor
    /// Packs downloading or updating in this session, so finishing them stamps "updated".
    private var active: Set<ObjectIdentifier> = []
    /// Areas whose tiles were marked stale and are waiting their turn to re-download.
    private var queuedUpdates: Set<ObjectIdentifier> = []
    private var invalidating: Set<ObjectIdentifier> = []
    private var packsObservation: NSKeyValueObservation?
    private var observers: [NSObjectProtocol] = []

    init(network: NetworkMonitor) {
        self.network = network
        packsObservation = MLNOfflineStorage.shared.observe(\.packs, options: [.initial, .new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.reload() }
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .MLNOfflinePackProgressChanged, object: nil, queue: .main) { [weak self] note in
            guard let pack = note.object as? MLNOfflinePack else { return }
            self?.progressChanged(pack)
        })
        observers.append(center.addObserver(forName: .MLNOfflinePackError, object: nil, queue: .main) { [weak self] note in
            let error = note.userInfo?[MLNOfflinePackUserInfoKey.error] as? NSError
            if let error, error.localizedDescription.contains("403") || error.localizedDescription.contains("429") {
                self?.lastError = "NOAA's server asked us to slow down. Downloads pause briefly and retry on their own."
            } else {
                self?.lastError = error?.localizedDescription
            }
        })
        importPreloadedChartsIfNeeded()
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    // MARK: - Preloaded charts

    /// If the app was built with charts preloaded (scripts/export-charts.sh), load them
    /// into the offline store once, so the chart works on first launch with no download.
    func importPreloadedChartsIfNeeded() {
        guard let bundled = Bundle.main.url(forResource: "preloaded-charts", withExtension: "db"),
              let size = (try? bundled.resourceValues(forKeys: [.fileSizeKey]))?.fileSize else { return }
        let key = "preloadedChartsImportedSize"
        guard UserDefaults.standard.integer(forKey: key) != size else { return }

        // The store merges from a writable copy.
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("preloaded-charts.db")
        try? FileManager.default.removeItem(at: copy)
        do { try FileManager.default.copyItem(at: bundled, to: copy) } catch {
            lastError = "Couldn't load the built-in charts: \(error.localizedDescription)"
            return
        }
        MLNOfflineStorage.shared.addContents(ofFile: copy.path) { [weak self] _, _, error in
            DispatchQueue.main.async {
                try? FileManager.default.removeItem(at: copy)
                if let error {
                    self?.lastError = "Couldn't load the built-in charts: \(error.localizedDescription)"
                } else {
                    UserDefaults.standard.set(size, forKey: key)
                }
            }
        }
    }

    // MARK: - Actions

    func add(name: String, bounds: MLNCoordinateBounds, mapStyle: MapStyle = .chart) {
        guard let styleURL = try? ChartStyle.localURL(for: mapStyle) else { return }
        let region = MLNTilePyramidOfflineRegion(styleURL: styleURL, bounds: bounds,
                                                 fromZoomLevel: Self.minZoom, toZoomLevel: Self.maxZoom)
        let info = ChartAreaInfo(name: name, created: Date(), updated: nil, mapStyle: mapStyle.rawValue)
        let context = (try? JSONEncoder().encode(info)) ?? Data(name.utf8)
        MLNOfflineStorage.shared.addPack(for: region, withContext: context) { [weak self] pack, error in
            DispatchQueue.main.async {
                if let error { self?.lastError = error.localizedDescription; return }
                guard pack != nil else { return }
                // Starts when nothing else is downloading (one area at a time).
                self?.maintain()
            }
        }
    }

    func delete(_ area: Area) {
        active.remove(area.id)
        MLNOfflineStorage.shared.removePack(area.pack) { [weak self] error in
            if let error { DispatchQueue.main.async { self?.lastError = error.localizedDescription } }
        }
    }

    /// Re-checks every tile with NOAA and downloads the ones that changed.
    func update(_ area: Area) {
        guard !invalidating.contains(area.id) else { return }
        invalidating.insert(area.id)
        MLNOfflineStorage.shared.invalidatePack(area.pack) { [weak self] error in
            DispatchQueue.main.async {
                self?.invalidating.remove(area.id)
                if let error { self?.lastError = error.localizedDescription; return }
                self?.queuedUpdates.insert(area.id)
                self?.maintain()
            }
        }
    }

    /// Run on launch, when the connection changes and when a download finishes.
    /// Downloads one area at a time, on Wi-Fi only: first unfinished or queued
    /// areas, then (if allowed) areas older than a week.
    func maintain() {
        guard network.isWiFi else { return }
        // Something already running (or just told to start)? Wait for it to finish.
        if areas.contains(where: { $0.isDownloading || (active.contains($0.id) && !$0.isComplete) }) { return }

        if let next = areas.first(where: { queuedUpdates.contains($0.id) || (!$0.isComplete && $0.state == .inactive) }) {
            queuedUpdates.remove(next.id)
            active.insert(next.id)
            next.pack.resume()
            return
        }
        if autoUpdateOnWiFi, let stale = areas.first(where: {
            $0.needsUpdate && !active.contains($0.id) && !invalidating.contains($0.id)
        }) {
            update(stale)
        }
    }

    // MARK: - Estimates

    /// Number of tiles a download of these bounds would fetch.
    static func tileCount(for bounds: MLNCoordinateBounds) -> Int {
        var total = 0
        for z in Int(minZoom)...Int(maxZoom) {
            let a = tile(bounds.sw, zoom: z), b = tile(bounds.ne, zoom: z)
            total += (abs(b.x - a.x) + 1) * (abs(b.y - a.y) + 1)
        }
        return total
    }

    private static func tile(_ c: CLLocationCoordinate2D, zoom: Int) -> (x: Int, y: Int) {
        let n = pow(2.0, Double(zoom))
        let lat = max(min(c.latitude, 85), -85) * .pi / 180
        let x = Int((c.longitude + 180) / 360 * n)
        let y = Int((1 - log(tan(lat) + 1 / cos(lat)) / .pi) / 2 * n)
        return (x, y)
    }

    // MARK: - Pack bookkeeping

    private func reload() {
        let packs = MLNOfflineStorage.shared.packs ?? []
        areas = packs.map { pack in
            let existing = areas.first { $0.pack === pack }
            return existing ?? Area(pack: pack, info: Self.info(from: pack))
        }
        packs.forEach { $0.requestProgress() }
        maintain()
    }

    private func progressChanged(_ pack: MLNOfflinePack) {
        guard let index = areas.firstIndex(where: { $0.pack === pack }) else { return }
        let progress = pack.progress
        areas[index].completed = progress.countOfResourcesCompleted
        areas[index].expected = progress.countOfResourcesExpected
        areas[index].bytes = progress.countOfBytesCompleted
        areas[index].state = pack.state

        let id = ObjectIdentifier(pack)
        if pack.state == .complete, active.contains(id) {
            active.remove(id)
            areas[index].info.updated = Date()
            if let data = try? JSONEncoder().encode(areas[index].info) {
                pack.setContext(data) { _ in }
            }
            maintain()
        } else if pack.state == .inactive {
            // Interrupted (app closed, signal lost) or waiting its turn.
            maintain()
        }
    }

    private static func info(from pack: MLNOfflinePack) -> ChartAreaInfo {
        if let info = try? JSONDecoder().decode(ChartAreaInfo.self, from: pack.context) { return info }
        let name = String(data: pack.context, encoding: .utf8) ?? "Chart area"
        return ChartAreaInfo(name: name, created: Date(), updated: Date())
    }
}
