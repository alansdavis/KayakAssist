import Foundation
import Observation

struct Waypoint: Codable, Hashable, Identifiable {
    var id = UUID()
    var position: LatLon
}

/// One leg of a route, between two waypoints.
struct Leg: Identifiable {
    let index: Int          // 0 = from waypoint 1 to 2
    let from: LatLon
    let to: LatLon
    var id: Int { index }
    var nm: Double { Nav.nm(from, to) }
    var bearingTrue: Double { Nav.bearing(from, to) }
}

/// A planned route: waypoints, paddling speed and start time.
struct PlannedRoute: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var waypoints: [Waypoint] = []
    var speedKnots: Double = 3.0
    var start: Date = PlannedRoute.defaultStart

    static var defaultStart: Date {
        let cal = Calendar.current
        let nine = cal.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
        return nine > Date() ? nine : cal.date(byAdding: .day, value: 1, to: nine) ?? nine
    }

    var points: [LatLon] { waypoints.map(\.position) }
    var geometry: RouteGeometry { RouteGeometry(points) }
    var totalNM: Double { geometry.totalNM }
    var duration: TimeInterval { speedKnots > 0 ? totalNM / speedKnots * 3600 : 0 }
    var finish: Date { start.addingTimeInterval(duration) }

    var legs: [Leg] {
        guard waypoints.count > 1 else { return [] }
        return (1..<waypoints.count).map { Leg(index: $0 - 1, from: points[$0 - 1], to: points[$0]) }
    }
}

/// Saved routes, and which one is shown on the map.
@Observable
final class RouteStore {
    private(set) var routes: [PlannedRoute] = []

    /// The route shown on the map and used for planned / predicted progress.
    var activeID: UUID? = UUID(uuidString: UserDefaults.standard.string(forKey: "activeRoute") ?? "") {
        didSet { UserDefaults.standard.set(activeID?.uuidString, forKey: "activeRoute") }
    }

    var active: PlannedRoute? { routes.first { $0.id == activeID } }

    init() { load() }

    func save(_ route: PlannedRoute) {
        if let i = routes.firstIndex(where: { $0.id == route.id }) { routes[i] = route } else { routes.append(route) }
        if activeID == nil { activeID = route.id }
        persist()
    }

    func delete(_ route: PlannedRoute) {
        routes.removeAll { $0.id == route.id }
        if activeID == route.id { activeID = routes.first?.id }
        persist()
    }

    /// A GPX file of the route (for sharing or other apps).
    func gpxFile(for route: PlannedRoute) -> URL {
        var lines = ["<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
                     "<gpx version=\"1.1\" creator=\"KayakAssist\" xmlns=\"http://www.topografix.com/GPX/1/1\">",
                     "  <rte>", "    <name>\(Self.xml(route.name))</name>"]
        for (i, w) in route.waypoints.enumerated() {
            lines.append(String(format: "    <rtept lat=\"%.6f\" lon=\"%.6f\"><name>%d</name></rtept>",
                                w.position.lat, w.position.lon, i + 1))
        }
        lines += ["  </rte>", "</gpx>"]
        let safe = route.name.replacingOccurrences(of: "[^A-Za-z0-9 _-]", with: "", options: .regularExpression)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent((safe.isEmpty ? "Route" : safe) + ".gpx")
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func xml(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    // MARK: - Storage

    private var fileURL: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                     appropriateFor: nil, create: true)
            .appendingPathComponent("routes.json")
    }

    private func persist() {
        guard let fileURL else { return }
        try? JSONEncoder().encode(routes).write(to: fileURL, options: .atomic)
    }

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode([PlannedRoute].self, from: data) else { return }
        routes = saved
    }
}
