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

    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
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
        if isTracking { resume() }
    }

    // MARK: - Control

    func start() {
        points = []
        startedAt = Date()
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
    var distanceNM: Double {
        guard points.count > 1 else { return 0 }
        var metres = 0.0
        for i in 1..<points.count { metres += points[i].location.distance(from: points[i - 1].location) }
        return metres / 1852
    }

    var elapsed: TimeInterval {
        guard let startedAt else { return 0 }
        return (isTracking ? Date() : (points.last?.time ?? startedAt)).timeIntervalSince(startedAt)
    }

    /// Average speed in knots.
    var averageKnots: Double { elapsed > 60 ? distanceNM / (elapsed / 3600) : 0 }

    /// Where you were at `date`, interpolated between saved points. Nil outside the track.
    func position(at date: Date) -> CLLocationCoordinate2D? {
        guard let first = points.first, let last = points.last,
              date >= first.time, date <= last.time else { return nil }
        guard let next = points.firstIndex(where: { $0.time >= date }) else { return last.coordinate }
        if next == 0 { return first.coordinate }
        let a = points[next - 1], b = points[next]
        let span = b.time.timeIntervalSince(a.time)
        let t = span > 0 ? date.timeIntervalSince(a.time) / span : 0
        return CLLocationCoordinate2D(latitude: a.latitude + (b.latitude - a.latitude) * t,
                                      longitude: a.longitude + (b.longitude - a.longitude) * t)
    }

    // MARK: - CLLocationManagerDelegate

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard isTracking else { return }
        var added = false
        for fix in locations where fix.horizontalAccuracy >= 0 && fix.horizontalAccuracy <= 100 {
            if let last = points.last, fix.timestamp.timeIntervalSince(last.time) < interval { continue }
            points.append(TrackPoint(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                                     time: fix.timestamp, speed: fix.speed))
            added = true
        }
        if added { save() }
    }

    // MARK: - Storage (survives the app being closed mid-trip)

    private struct Saved: Codable {
        var isTracking: Bool
        var startedAt: Date?
        var points: [TrackPoint]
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
        let saved = Saved(isTracking: isTracking, startedAt: startedAt, points: points)
        try? JSONEncoder().encode(saved).write(to: fileURL, options: .atomic)
    }

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        isTracking = saved.isTracking
        startedAt = saved.startedAt
        points = saved.points
    }
}
