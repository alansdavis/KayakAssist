import Foundation
import MapLibre
import Observation

/// The chart's visible area, updated continuously while you pan or zoom, so things drawn
/// on top of the map (the wind streaks) move with the chart instead of sliding over it.
/// Only the views that read it redraw.
@Observable
final class LiveViewport {
    var bounds: MLNCoordinateBounds?

    /// Web Mercator y for a latitude (larger = further north).
    static func mercY(_ lat: Double) -> Double {
        let r = lat * .pi / 180
        return log(tan(.pi / 4 + r / 2))
    }

    static func lat(fromMercY y: Double) -> Double {
        (2 * atan(exp(y)) - .pi / 2) * 180 / .pi
    }

    /// Chart position → point in a view of `size` showing `bounds`.
    static func point(_ p: LatLon, in b: MLNCoordinateBounds, size: CGSize) -> CGPoint {
        let top = mercY(b.ne.latitude), bottom = mercY(b.sw.latitude)
        let x = (p.lon - b.sw.longitude) / (b.ne.longitude - b.sw.longitude) * size.width
        let y = (top - mercY(p.lat)) / (top - bottom) * size.height
        return CGPoint(x: x, y: y)
    }

    /// Point in the view → chart position.
    static func position(_ pt: CGPoint, in b: MLNCoordinateBounds, size: CGSize) -> LatLon {
        let top = mercY(b.ne.latitude), bottom = mercY(b.sw.latitude)
        let lon = b.sw.longitude + Double(pt.x / size.width) * (b.ne.longitude - b.sw.longitude)
        let y = top - Double(pt.y / size.height) * (top - bottom)
        return LatLon(lat: lat(fromMercY: y), lon: lon)
    }
}
