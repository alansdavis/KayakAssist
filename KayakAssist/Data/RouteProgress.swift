import Foundation

/// How you're doing against the active route.
struct ProgressReport {
    /// Positive: ahead of plan; negative: behind. Minutes at your paddling speed.
    let aheadMinutes: Double
    /// Distance from the route line.
    let offRouteNM: Double
    /// Distance covered along the route.
    let doneNM: Double
    let remainingNM: Double
    /// Estimated arrival at the last waypoint.
    let eta: Date
    /// Estimated time at each waypoint not yet reached (index into the route's waypoints).
    let waypointETAs: [(index: Int, time: Date)]
}

/// Planned (blue), actual (fuchsia) and predicted (red) progress along a route.
enum RouteProgress {
    /// Where the plan says you should be at `date`: start time plus planned speed.
    /// Before the start you're at the first waypoint; after the finish, at the last.
    static func plannedPosition(_ route: PlannedRoute, at date: Date) -> LatLon? {
        guard route.waypoints.count > 1 else { return nil }
        let hours = max(0, date.timeIntervalSince(route.start)) / 3600
        return route.geometry.position(atNM: hours * route.speedKnots)
    }

    static func report(_ route: PlannedRoute, current: LatLon, now: Date, speedKnots: Double) -> ProgressReport? {
        let geometry = route.geometry
        guard route.waypoints.count > 1, speedKnots > 0 else { return nil }
        let projection = geometry.project(current)
        let plannedNM = min(geometry.totalNM, max(0, now.timeIntervalSince(route.start)) / 3600 * route.speedKnots)
        let ahead = (projection.alongNM - plannedNM) / speedKnots * 60
        let remaining = max(0, geometry.totalNM - projection.alongNM)
        let etas = geometry.cumulativeNM.enumerated()
            .filter { $0.element > projection.alongNM }
            .map { (index: $0.offset, time: now.addingTimeInterval(($0.element - projection.alongNM) / speedKnots * 3600)) }
        return ProgressReport(aheadMinutes: ahead, offRouteNM: projection.offNM, doneNM: projection.alongNM,
                              remainingNM: remaining,
                              eta: now.addingTimeInterval(remaining / speedKnots * 3600),
                              waypointETAs: etas)
    }

    /// The way you're expected to go from here: straight to the next waypoint, then the rest of the route.
    static func predictedPath(_ route: PlannedRoute, from current: LatLon) -> [LatLon] {
        guard route.waypoints.count > 1 else { return [] }
        let leg = route.geometry.project(current).leg
        return [current] + route.points.suffix(from: leg + 1)
    }

    /// Where you'll be at `date` if you keep your speed along the predicted path.
    static func predictedPosition(path: [LatLon], now: Date, speedKnots: Double, at date: Date) -> LatLon? {
        guard path.count > 1, date >= now else { return nil }
        return RouteGeometry(path).position(atNM: date.timeIntervalSince(now) / 3600 * speedKnots)
    }
}
