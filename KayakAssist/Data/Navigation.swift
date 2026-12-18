import CoreLocation
import Foundation

/// A position that can be compared, saved and sent to the map.
struct LatLon: Codable, Hashable {
    var lat: Double
    var lon: Double

    init(lat: Double, lon: Double) { self.lat = lat; self.lon = lon }
    init(_ c: CLLocationCoordinate2D) { lat = c.latitude; lon = c.longitude }

    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
}

/// Distances, bearings and positions along a line, in nautical units.
enum Nav {
    static let earthRadius = 6_371_000.0
    static let metresPerNM = 1852.0

    /// Magnetic variation for midcoast Maine, about 15° west (WMM, 2025–2026).
    /// Magnetic bearing = true bearing + west variation.
    static let variationWest = 15.0

    static func metres(_ a: LatLon, _ b: LatLon) -> Double {
        let la1 = a.lat * .pi / 180, la2 = b.lat * .pi / 180
        let dLat = la2 - la1, dLon = (b.lon - a.lon) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(la1) * cos(la2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(h)))
    }

    static func nm(_ a: LatLon, _ b: LatLon) -> Double { metres(a, b) / metresPerNM }

    /// True bearing from a to b, 0–360°.
    static func bearing(_ a: LatLon, _ b: LatLon) -> Double {
        let la1 = a.lat * .pi / 180, la2 = b.lat * .pi / 180, dLon = (b.lon - a.lon) * .pi / 180
        let y = sin(dLon) * cos(la2)
        let x = cos(la1) * sin(la2) - sin(la1) * cos(la2) * cos(dLon)
        let deg = atan2(y, x) * 180 / .pi
        return (deg + 360).truncatingRemainder(dividingBy: 360)
    }

    static func magnetic(_ trueBearing: Double) -> Double {
        (trueBearing + variationWest + 360).truncatingRemainder(dividingBy: 360)
    }

    static func interpolate(_ a: LatLon, _ b: LatLon, _ f: Double) -> LatLon {
        LatLon(lat: a.lat + (b.lat - a.lat) * f, lon: a.lon + (b.lon - a.lon) * f)
    }

    /// "117°T / 132°M"
    static func bearingText(_ trueBearing: Double) -> String {
        String(format: "%03.0f°T / %03.0f°M", trueBearing, magnetic(trueBearing))
    }
}

/// A polyline with distances measured along it.
struct RouteGeometry {
    let points: [LatLon]
    /// Distance from the start to each point, in nm.
    let cumulativeNM: [Double]

    init(_ points: [LatLon]) {
        self.points = points
        var total = 0.0
        var cumulative = [0.0]
        for i in points.indices.dropFirst() {
            total += Nav.nm(points[i - 1], points[i])
            cumulative.append(total)
        }
        cumulativeNM = points.isEmpty ? [] : cumulative
    }

    var totalNM: Double { cumulativeNM.last ?? 0 }

    /// The point `distance` nm along the line (clamped to its ends).
    func position(atNM distance: Double) -> LatLon? {
        guard let first = points.first else { return nil }
        guard points.count > 1, distance > 0 else { return first }
        if distance >= totalNM { return points.last }
        guard let i = cumulativeNM.firstIndex(where: { $0 >= distance }), i > 0 else { return first }
        let span = cumulativeNM[i] - cumulativeNM[i - 1]
        let f = span > 0 ? (distance - cumulativeNM[i - 1]) / span : 0
        return Nav.interpolate(points[i - 1], points[i], f)
    }

    /// Closest point on the line to `p`: how far along it is, how far off it you are,
    /// and which leg (0 = first) it falls on.
    func project(_ p: LatLon) -> (alongNM: Double, offNM: Double, leg: Int) {
        guard points.count > 1 else { return (0, points.first.map { Nav.nm($0, p) } ?? 0, 0) }
        var best = (alongNM: 0.0, offNM: Double.greatestFiniteMagnitude, leg: 0)
        for i in 1..<points.count {
            let a = points[i - 1], b = points[i]
            // Local flat projection around a, in metres.
            let k = cos(a.lat * .pi / 180)
            let bx = (b.lon - a.lon) * k, by = b.lat - a.lat
            let px = (p.lon - a.lon) * k, py = p.lat - a.lat
            let len2 = bx * bx + by * by
            let t = len2 > 0 ? max(0, min(1, (px * bx + py * by) / len2)) : 0
            let foot = Nav.interpolate(a, b, t)
            let off = Nav.nm(foot, p)
            if off < best.offNM {
                best = (cumulativeNM[i - 1] + (cumulativeNM[i] - cumulativeNM[i - 1]) * t, off, i - 1)
            }
        }
        return best
    }
}
