import SwiftUI
import CoreLocation
import MapLibre

/// The NOAA chart, with your position. Tiles come from the offline store when
/// they have been downloaded, so this works with no signal.
struct ChartMapView: UIViewRepresentable {
    var center = CLLocationCoordinate2D(latitude: 43.97, longitude: -69.34) // Muscongus Bay
    var zoom = 12.0

    func makeUIView(context: Context) -> MLNMapView {
        let styleURL = try? ChartStyle.localURL()
        let map = MLNMapView(frame: .zero, styleURL: styleURL)
        map.setCenter(center, zoomLevel: zoom, animated: false)
        map.maximumZoomLevel = 16
        map.showsUserLocation = true
        map.showsScale = true
        map.compassView.compassVisibility = .visible
        map.logoView.isHidden = true
        map.attributionButton.isHidden = false
        // Lower frame rate saves battery; charts don't need 60 fps.
        map.preferredFramesPerSecond = .lowPower
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {}
}
