import CoreLocation
import MapLibre
import Observation

/// Lets SwiftUI controls (zoom buttons, locate) drive the map view.
@Observable
final class MapController {
    @ObservationIgnored weak var mapView: MLNMapView?

    /// Zoom by half steps by default, so there are more stops between chart scales.
    func zoom(by delta: Double) {
        guard let map = mapView else { return }
        let target = min(max(map.zoomLevel + delta, map.minimumZoomLevel), map.maximumZoomLevel)
        map.setZoomLevel(target, animated: true)
    }

    /// Centers on your position and keeps following it until you pan the chart.
    /// Uses the map's own fix if it has one, otherwise the app's location service.
    func locate(fallback: CLLocation?) {
        guard let map = mapView else { return }
        let fix = map.userLocation?.location ?? fallback
        if let coordinate = fix?.coordinate, CLLocationCoordinate2DIsValid(coordinate),
           coordinate.latitude != 0 || coordinate.longitude != 0 {
            map.setCenter(coordinate, animated: true)
        }
        map.showsUserLocation = true
        map.setUserTrackingMode(.follow, animated: true, completionHandler: nil)
    }
}
