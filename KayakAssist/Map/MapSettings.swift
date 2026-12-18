import Foundation
import Observation

/// What the map home shows. Changed from the long-press tool grid.
@Observable
final class MapSettings {
    var showTimeline = true
    var showZoomButtons = true
    var overlays: Set<Overlay> = [.wind, .current, .tide, .route, .course]

    func toggle(_ overlay: Overlay) {
        if overlays.contains(overlay) { overlays.remove(overlay) } else { overlays.insert(overlay) }
    }
}
