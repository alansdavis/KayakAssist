import Foundation
import Observation

/// What the map home shows. Changed from the long-press tool grid.
@Observable
final class MapSettings {
    var showTimeline = false
    var showZoomButtons = true
    var overlays: Set<Overlay> = [.wind, .current, .tide, .route, .track, .course]

    /// Remembered between launches.
    var detail: ChartDetail = ChartDetail(rawValue: UserDefaults.standard.integer(forKey: "chartDetail")) ?? .standard {
        didSet { UserDefaults.standard.set(detail.rawValue, forKey: "chartDetail") }
    }

    func toggle(_ overlay: Overlay) {
        if overlays.contains(overlay) { overlays.remove(overlay) } else { overlays.insert(overlay) }
    }
}
