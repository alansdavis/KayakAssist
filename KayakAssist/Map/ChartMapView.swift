import SwiftUI
import CoreLocation
import MapLibre

/// The NOAA chart, with your position. Pan with one finger, pinch or double-tap
/// to zoom. Long press calls `onLongPress` (opens the tool grid).
/// Tiles come from the offline store when downloaded, so this works with no signal.
struct ChartMapView: UIViewRepresentable {
    var controller: MapController
    var onLongPress: () -> Void = {}
    var center = CLLocationCoordinate2D(latitude: 43.97, longitude: -69.34) // Muscongus Bay
    var zoom = 12.0

    func makeCoordinator() -> Coordinator { Coordinator(onLongPress: onLongPress) }

    func makeUIView(context: Context) -> MLNMapView {
        let styleURL = try? ChartStyle.localURL()
        let map = MLNMapView(frame: .zero, styleURL: styleURL)
        map.setCenter(center, zoomLevel: zoom, animated: false)
        map.minimumZoomLevel = 5
        map.maximumZoomLevel = 18

        // Pan and zoom; rotation and tilt off so the chart stays north-up and flat.
        map.isScrollEnabled = true
        map.isZoomEnabled = true
        map.isRotateEnabled = false
        map.isPitchEnabled = false

        map.showsUserLocation = true
        map.showsScale = true
        map.logoView.isHidden = true
        map.attributionButton.isHidden = false
        map.compassView.compassVisibility = .hidden // always north-up
        // Lower frame rate saves battery; charts don't need 60 fps.
        map.preferredFramesPerSecond = .lowPower

        let press = UILongPressGestureRecognizer(target: context.coordinator,
                                                 action: #selector(Coordinator.longPressed(_:)))
        press.minimumPressDuration = 0.5
        map.addGestureRecognizer(press)

        controller.mapView = map
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        context.coordinator.onLongPress = onLongPress
        controller.mapView = map
    }

    final class Coordinator: NSObject {
        var onLongPress: () -> Void
        init(onLongPress: @escaping () -> Void) { self.onLongPress = onLongPress }

        @objc func longPressed(_ gesture: UILongPressGestureRecognizer) {
            if gesture.state == .began { onLongPress() }
        }
    }
}
