import CoreLocation
import Foundation
import Observation

/// One recorded position.
struct TrackPoint: Codable, Equatable {
    let latitude: Double
    let longitude: Double
    let time: Date
    /// Metres per second, or -1 if unknown.
    let speed: Double
    /// Direction of travel, degrees true, or nil if unknown.
    var course: Double? = nil

    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
}

/// A track kept with "Save".
struct SavedTrack: Codable {
    let name: String
    let startedAt: Date
    let points: [TrackPoint]
}

/// What the app lists about a saved track.
struct SavedTrackInfo: Identifiable {
    let url: URL
    let name: String
    let startedAt: Date
    let distanceNM: Double
    var id: URL { url }
}

extension Array where Element == TrackPoint {
    /// Total distance in nautical miles.
    var distanceNM: Double {
        guard count > 1 else { return 0 }
        var metres = 0.0
        for i in 1..<count { metres += self[i].location.distance(from: self[i - 1].location) }
        return metres / 1852
    }
}

/// Records your track while paddling, saving a point at most once per `interval`.
///
/// Power: a kayak moves ~1.5 m/s, so GPS only wakes the app after roughly half an
/// interval's worth of movement (distance filter), nothing is recorded while you
/// sit still, and long intervals use coarser (cheaper) accuracy.
/// Keeps recording with the screen off; the blue location pill shows while it does.
@Observable
final class TrackService: NSObject, CLLocationManagerDelegate {
    static let intervalRange: ClosedRange<TimeInterval> = 10...3600
    static let intervalChoices: [TimeInterval] = [10, 30, 60, 120, 300, 600, 900, 1800, 3600]
    static let defaultInterval: TimeInterval = 30

    private(set) var isTracking = false
    private(set) var points: [TrackPoint] = []
    private(set) var startedAt: Date?
    /// The current track has been saved and nothing was added since.
    private(set) var isSaved = false
    private(set) var savedTracks: [SavedTrackInfo] = []

    /// Simulator only: how much faster than real time the GPX file plays (1, 10 or 60),
    /// so speeds and times read as they would on the water. Always 1 on a real phone.
    var timeScale: Double = TrackService.storedTimeScale {
        didSet { UserDefaults.standard.set(timeScale, forKey: "trackTimeScale") }
    }

    /// Seconds between saved points: 10 s to 60 min, 30 s by default. Remembered.
    var interval: TimeInterval = TrackService.storedInterval {
        didSet {
            let clamped = min(max(interval, Self.intervalRange.lowerBound), Self.intervalRange.upperBound)
            if clamped != interval { interval = clamped } // doesn't re-run didSet
            UserDefaults.standard.set(interval, forKey: "trackInterval")
            if isTracking { configure() }
        }
    }

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .otherNavigation
        manager.pausesLocationUpdatesAutomatically = false
        load()
        loadSavedList()
        if isTracking { resume() }
    }

    // MARK: - Control

    /// Starts a new, empty track (the current one should be saved or discarded first).
    func start() {
        points = []
        startedAt = Date()
        isSaved = false
        isTracking = true
        save()
        resume()
    }

    /// Carries on recording the current track after a stop.
    func continueTrack() {
        guard !isTracking else { return }
        if startedAt == nil { startedAt = Date() }
        isTracking = true
        save()
        resume()
    }

    func stop() {
        isTracking = false
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        save()
    }

    var hasUnsavedTrack: Bool { !points.isEmpty && !isSaved }

    var defaultName: String {
        "Paddle " + (startedAt ?? Date()).formatted(date: .abbreviated, time: .shortened)
    }

    /// Keeps a copy of the current track under Tracks/ in the app's files.
    func saveCurrent(name: String) {
        guard !points.isEmpty, let dir = Self.tracksFolder else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let track = SavedTrack(name: trimmed.isEmpty ? defaultName : trimmed,
                               startedAt: startedAt ?? points[0].time, points: points)
        let url = dir.appendingPathComponent("\(UUID().uuidString).json")
        do {
            try JSONEncoder().encode(track).write(to: url, options: .atomic)
            isSaved = true
            save()
            loadSavedList()
        } catch {
            print("Couldn't save track: \(error)")
        }
    }

    /// Clears the current track from the map without saving it.
    func discardCurrent() {
        if isTracking { stop() }
        points = []
        startedAt = nil
        isSaved = false
        save()
    }

    private func resume() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        configure()
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
    }

    private func configure() {
        manager.distanceFilter = max(10, min(interval * 0.75, 500))
        manager.desiredAccuracy = interval >= 300 ? kCLLocationAccuracyHundredMeters
                                                  : kCLLocationAccuracyNearestTenMeters
    }

    // MARK: - Stats

    /// Total distance in nautical miles.
    var distanceNM: Double { points.distanceNM }

    var elapsed: TimeInterval {
        guard let startedAt else { return 0 }
        let real = (isTracking ? Date() : (points.last?.time ?? startedAt)).timeIntervalSince(startedAt)
        return real * timeScale
    }

    /// Speed at the latest point, in knots (nil if unknown).
    var currentKnots: Double? {
        guard let speed = points.last?.speed, speed >= 0 else { return nil }
        return speed / timeScale * 3600 / 1852
    }

    /// Average speed in knots.
    var averageKnots: Double { elapsed > 60 ? distanceNM / (elapsed / 3600) : 0 }

    /// Direction of travel at the latest point, degrees true.
    var currentHeading: Double? {
        if let course = points.last?.course { return course }
        guard points.count > 1 else { return nil }
        let a = points[points.count - 2], b = points[points.count - 1]
        return Nav.bearing(LatLon(a.coordinate), LatLon(b.coordinate))
    }

    /// Time spent moving (stops of more than 2 minutes, e.g. breaks on shore, left out).
    var movingTime: TimeInterval {
        guard points.count > 1 else { return 0 }
        var total = 0.0
        for i in 1..<points.count {
            let gap = points[i].time.timeIntervalSince(points[i - 1].time)
            let metres = points[i].location.distance(from: points[i - 1].location)
            let knots = gap > 0 ? metres / gap * 3600 / 1852 / timeScale : 0
            if knots >= 0.5 || gap <= 120 / timeScale { total += gap }
        }
        return total * timeScale
    }

    /// Average speed while moving, in knots.
    var movingKnots: Double { movingTime > 60 ? distanceNM / (movingTime / 3600) : 0 }

    func deleteSaved(_ track: SavedTrackInfo) {
        try? FileManager.default.removeItem(at: track.url)
        loadSavedList()
    }

    /// A GPX file of a saved track.
    func gpxFile(for track: SavedTrackInfo) -> URL? {
        guard let data = try? Data(contentsOf: track.url),
              let saved = try? JSONDecoder().decode(SavedTrack.self, from: data) else { return nil }
        return Self.gpx(name: saved.name, points: saved.points)
    }

    /// A GPX file of the current track.
    func currentGPXFile() -> URL? { points.isEmpty ? nil : Self.gpx(name: defaultName, points: points) }

    private static func gpx(name: String, points: [TrackPoint]) -> URL {
        let iso = ISO8601DateFormatter()
        var lines = ["<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
                     "<gpx version=\"1.1\" creator=\"KayakAssist\" xmlns=\"http://www.topografix.com/GPX/1/1\">",
                     "  <trk><name>\(RouteStore.xml(name))</name><trkseg>"]
        for p in points {
            lines.append(String(format: "    <trkpt lat=\"%.6f\" lon=\"%.6f\">", p.latitude, p.longitude)
                         + "<time>\(iso.string(from: p.time))</time></trkpt>")
        }
        lines += ["  </trkseg></trk>", "</gpx>"]
        let safe = name.replacingOccurrences(of: "[^A-Za-z0-9 _-]", with: "", options: .regularExpression)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent((safe.isEmpty ? "Track" : safe) + ".gpx")
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Where you were at `date` (nil before the track starts; your last point after it ends).
    func position(at date: Date) -> CLLocationCoordinate2D? { points.position(at: date) }

    // MARK: - CLLocationManagerDelegate

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard isTracking else { return }
        var added = false
        for fix in locations where fix.horizontalAccuracy >= 0 && fix.horizontalAccuracy <= 100 {
            if let last = points.last, fix.timestamp.timeIntervalSince(last.time) < interval { continue }
            points.append(TrackPoint(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                                     time: fix.timestamp, speed: fix.speed,
                                     course: fix.course >= 0 ? fix.course : nil))
            added = true
        }
        if added {
            isSaved = false
            save()
        }
    }

    // MARK: - Storage (survives the app being closed mid-trip)

    private struct Saved: Codable {
        var isTracking: Bool
        var startedAt: Date?
        var points: [TrackPoint]
        var isSaved: Bool?
    }

    private static var storedTimeScale: Double {
        #if targetEnvironment(simulator)
        let value = UserDefaults.standard.double(forKey: "trackTimeScale")
        return value > 0 ? value : 1
        #else
        return 1
        #endif
    }

    private static var tracksFolder: URL? {
        guard let base = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: true) else { return nil }
        let dir = base.appendingPathComponent("Tracks", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func loadSavedList() {
        guard let dir = Self.tracksFolder,
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return }
        savedTracks = files.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url),
                  let track = try? JSONDecoder().decode(SavedTrack.self, from: data) else { return nil }
            return SavedTrackInfo(url: url, name: track.name, startedAt: track.startedAt,
                                  distanceNM: track.points.distanceNM)
        }
        .sorted { $0.startedAt > $1.startedAt }
    }

    private static var storedInterval: TimeInterval {
        let value = UserDefaults.standard.double(forKey: "trackInterval")
        return value > 0 ? value : defaultInterval
    }

    private var fileURL: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                     appropriateFor: nil, create: true)
            .appendingPathComponent("current-track.json")
    }

    private func save() {
        guard let fileURL else { return }
        let saved = Saved(isTracking: isTracking, startedAt: startedAt, points: points, isSaved: isSaved)
        try? JSONEncoder().encode(saved).write(to: fileURL, options: .atomic)
    }

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        isTracking = saved.isTracking
        startedAt = saved.startedAt
        points = saved.points
        isSaved = saved.isSaved ?? false
    }
}
