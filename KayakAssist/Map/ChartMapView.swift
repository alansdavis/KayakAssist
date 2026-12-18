import SwiftUI
import CoreLocation
import MapLibre

/// The NOAA chart, with your position. Pan with one finger, pinch or double-tap
/// to zoom. Long press calls `onLongPress` (opens the tool grid).
/// Tiles come from the offline store when downloaded, so this works with no signal.
struct ChartMapView: UIViewRepresentable {
    var controller: MapController
    var detail: ChartDetail = .standard
    /// Offline, the chart stops asking for tiles past the downloaded zoom and enlarges those instead.
    var online: Bool = true
    var showsUserLocation = true
    var onLongPress: () -> Void = {}
    var onRegionChange: ((MLNCoordinateBounds, Double) -> Void)? = nil
    /// Recorded track to draw (empty hides it).
    var track: [CLLocationCoordinate2D] = []
    /// Where you were at the timeline's time, if on the track.
    var trackMarker: CLLocationCoordinate2D? = nil
    var center = CLLocationCoordinate2D(latitude: 43.97, longitude: -69.34) // Muscongus Bay
    var zoom = 12.0

    private static func same(_ a: CLLocationCoordinate2D?, _ b: CLLocationCoordinate2D?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): a.latitude == b.latitude && a.longitude == b.longitude
        default: false
        }
    }

    private var tileMaxZoom: Double { online ? 18 : ChartAreaStore.maxZoom }

    func makeCoordinator() -> Coordinator {
        Coordinator(detail: detail, maxZoom: tileMaxZoom, onLongPress: onLongPress, onRegionChange: onRegionChange)
    }

    func makeUIView(context: Context) -> MLNMapView {
        let styleURL = try? ChartStyle.localURL()
        let map = MLNMapView(frame: .zero, styleURL: styleURL)
        map.delegate = context.coordinator
        map.setCenter(center, zoomLevel: zoom, animated: false)
        map.minimumZoomLevel = 5
        map.maximumZoomLevel = 18

        // Pan and zoom; rotation and tilt off so the chart stays north-up and flat.
        map.isScrollEnabled = true
        map.isZoomEnabled = true
        map.isRotateEnabled = false
        map.isPitchEnabled = false

        map.showsUserLocation = showsUserLocation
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
        let coordinator = context.coordinator
        coordinator.onLongPress = onLongPress
        coordinator.onRegionChange = onRegionChange
        controller.mapView = map
        if coordinator.detail != detail || coordinator.maxZoom != tileMaxZoom {
            coordinator.detail = detail
            coordinator.maxZoom = tileMaxZoom
            if let style = map.style { ChartStyle.apply(detail, maxZoom: tileMaxZoom, to: style) }
        }
        if coordinator.track.count != track.count || !Self.same(coordinator.trackMarker, trackMarker) {
            coordinator.track = track
            coordinator.trackMarker = trackMarker
            if let style = map.style { coordinator.renderTrack(on: style) }
        }
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        var detail: ChartDetail
        var maxZoom: Double
        var onLongPress: () -> Void
        var onRegionChange: ((MLNCoordinateBounds, Double) -> Void)?
        var track: [CLLocationCoordinate2D] = []
        var trackMarker: CLLocationCoordinate2D?

        init(detail: ChartDetail, maxZoom: Double, onLongPress: @escaping () -> Void,
             onRegionChange: ((MLNCoordinateBounds, Double) -> Void)?) {
            self.detail = detail
            self.maxZoom = maxZoom
            self.onLongPress = onLongPress
            self.onRegionChange = onRegionChange
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            ChartStyle.apply(detail, maxZoom: maxZoom, to: style)
            renderTrack(on: style)
            onRegionChange?(mapView.visibleCoordinateBounds, mapView.zoomLevel)
        }

        func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) {
            onRegionChange?(mapView.visibleCoordinateBounds, mapView.zoomLevel)
        }

        /// Track line and the timeline's position marker, drawn above the chart.
        func renderTrack(on style: MLNStyle) {
            let line: MLNShape? = track.count > 1
                ? track.withUnsafeBufferPointer { MLNPolylineFeature(coordinates: $0.baseAddress!, count: UInt($0.count)) }
                : nil
            if let source = style.source(withIdentifier: "track") as? MLNShapeSource {
                source.shape = line
            } else {
                let source = MLNShapeSource(identifier: "track", shape: line, options: nil)
                style.addSource(source)
                let layer = MLNLineStyleLayer(identifier: "track-line", source: source)
                layer.lineColor = NSExpression(forConstantValue: UIColor.systemBlue)
                layer.lineWidth = NSExpression(forConstantValue: 3)
                layer.lineJoin = NSExpression(forConstantValue: "round")
                layer.lineCap = NSExpression(forConstantValue: "round")
                style.addLayer(layer)
            }

            var point: MLNPointFeature?
            if let trackMarker {
                point = MLNPointFeature()
                point?.coordinate = trackMarker
            }
            if let source = style.source(withIdentifier: "track-marker") as? MLNShapeSource {
                source.shape = point
            } else {
                let source = MLNShapeSource(identifier: "track-marker", shape: point, options: nil)
                style.addSource(source)
                let dot = MLNCircleStyleLayer(identifier: "track-marker-dot", source: source)
                dot.circleRadius = NSExpression(forConstantValue: 7)
                dot.circleColor = NSExpression(forConstantValue: UIColor.white)
                dot.circleStrokeColor = NSExpression(forConstantValue: UIColor.systemBlue)
                dot.circleStrokeWidth = NSExpression(forConstantValue: 3)
                style.addLayer(dot)
            }
        }

        @objc func longPressed(_ gesture: UILongPressGestureRecognizer) {
            if gesture.state == .began { onLongPress() }
        }
    }
}
