import CoreLocation
import MapLibre
import Observation

/// Lets SwiftUI controls (zoom buttons, recenter) drive the map view.
@Observable
final class MapController {
    @ObservationIgnored weak var mapView: MLNMapView?

    func zoom(by delta: Double) {
        guard let map = mapView else { return }
        let target = min(max(map.zoomLevel + delta, map.minimumZoomLevel), map.maximumZoomLevel)
        map.setZoomLevel(target, animated: true)
    }

    func recenterOnUser() {
        guard let map = mapView, let coordinate = map.userLocation?.location?.coordinate,
              CLLocationCoordinate2DIsValid(coordinate) else { return }
        map.setCenter(coordinate, animated: true)
    }
}
