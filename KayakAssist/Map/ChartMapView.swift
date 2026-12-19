import SwiftUI
import CoreLocation
import MapLibre

/// The NOAA chart, with your position. Pan with one finger, pinch or double-tap
/// to zoom. Long press calls `onLongPress` (opens the tool grid).
/// Tiles come from the offline store when downloaded, so this works with no signal.
struct ChartMapView: UIViewRepresentable {
    var controller: MapController
    var detail: ChartDetail = .standard
    /// Base map: NOAA chart, USGS topo, or topo over aerial photos.
    var mapStyle: MapStyle = .chart
    /// Offline, the chart stops asking for tiles past the downloaded zoom and enlarges those instead.
    var online: Bool = true
    var showsUserLocation = true
    var onLongPress: () -> Void = {}
    var onRegionChange: ((MLNCoordinateBounds, Double) -> Void)? = nil
    /// Kept up to date every frame while the chart moves.
    var viewport: LiveViewport? = nil
    /// Recorded track to draw (empty hides it).
    var trackPoints: [TrackPoint] = []
    /// The timeline's time: the track is shown up to here, with a marker. Nil shows it all.
    var trackTime: Date? = nil
    /// Keep your position centred (while recording). Dragging the chart pauses this;
    /// it re-centres after a short pause.
    var followUser = false
    /// Route, planned / predicted progress, arrows and shaded areas.
    var overlays = MapOverlays()
    /// Coloured forecast layer pictures (wind, waves, rain…) drawn just above the chart.
    var fields: [FieldImage] = []
    /// How strongly the forecast layer is drawn, 0–1.
    var fieldOpacity: Double = 0.55
    /// Tap on the chart (not on a waypoint). Nil: taps do nothing.
    var onMapTap: ((CLLocationCoordinate2D) -> Void)? = nil
    /// Tap on a route waypoint (index).
    var onWaypointTap: ((Int) -> Void)? = nil
    static let defaultCenter = CLLocationCoordinate2D(latitude: 43.97, longitude: -69.34) // Muscongus Bay
    var center = ChartMapView.defaultCenter
    var zoom = 12.0

    private var tileMaxZoom: Double { online ? mapStyle.maxZoom : min(mapStyle.maxZoom, ChartAreaStore.maxZoom) }

    func makeCoordinator() -> Coordinator {
        Coordinator(detail: detail, mapStyle: mapStyle, maxZoom: tileMaxZoom, onLongPress: onLongPress, onRegionChange: onRegionChange)
    }

    func makeUIView(context: Context) -> MLNMapView {
        let styleURL = try? ChartStyle.localURL(for: mapStyle)
        let map = MLNMapView(frame: .zero, styleURL: styleURL)
        map.delegate = context.coordinator
        map.automaticallyAdjustsContentInset = true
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

        // Single tap (for route editing); waits for the map's own double-tap-to-zoom to fail.
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        for recognizer in map.gestureRecognizers ?? [] {
            if let double = recognizer as? UITapGestureRecognizer, double.numberOfTapsRequired == 2 {
                tap.require(toFail: double)
            }
        }
        map.addGestureRecognizer(tap)

        controller.mapView = map
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onLongPress = onLongPress
        coordinator.onRegionChange = onRegionChange
        coordinator.viewport = viewport
        coordinator.onMapTap = onMapTap
        coordinator.onWaypointTap = onWaypointTap
        controller.mapView = map
        if coordinator.fields != fields || coordinator.fieldOpacity != fieldOpacity {
            coordinator.fields = fields
            coordinator.fieldOpacity = fieldOpacity
            if let style = map.style { FieldImage.apply(fields, opacity: fieldOpacity, to: style) }
        }
        if coordinator.overlays != overlays {
            coordinator.overlays = overlays
            if let style = map.style { OverlayLayers.render(overlays, on: style) }
        }
        if coordinator.detail != detail || coordinator.maxZoom != tileMaxZoom || coordinator.mapStyle != mapStyle {
            coordinator.detail = detail
            coordinator.maxZoom = tileMaxZoom
            coordinator.mapStyle = mapStyle
            if let style = map.style { ChartStyle.apply(mapStyle, detail: detail, maxZoom: tileMaxZoom, to: style) }
        }
        if coordinator.followUser != followUser {
            coordinator.followUser = followUser
            if followUser { map.setUserTrackingMode(.follow, animated: true, completionHandler: nil) }
            else { coordinator.cancelRefollow() }
        }
        if coordinator.trackPoints.count != trackPoints.count || coordinator.trackTime != trackTime {
            coordinator.trackPoints = trackPoints
            coordinator.trackTime = trackTime
            if let style = map.style { TrackLayers.render(trackPoints, upTo: trackTime, on: style) }
        }
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        var detail: ChartDetail
        var mapStyle: MapStyle
        var maxZoom: Double
        var onLongPress: () -> Void
        var onRegionChange: ((MLNCoordinateBounds, Double) -> Void)?
        weak var viewport: LiveViewport?
        var trackPoints: [TrackPoint] = []
        var trackTime: Date?
        var followUser = false
        var overlays = MapOverlays()
        var fields: [FieldImage] = []
        var fieldOpacity = 0.55
        var onMapTap: ((CLLocationCoordinate2D) -> Void)?
        var onWaypointTap: ((Int) -> Void)?
        private var refollow: DispatchWorkItem?
        static let refollowDelay: TimeInterval = 10

        init(detail: ChartDetail, mapStyle: MapStyle, maxZoom: Double, onLongPress: @escaping () -> Void,
             onRegionChange: ((MLNCoordinateBounds, Double) -> Void)?) {
            self.detail = detail
            self.mapStyle = mapStyle
            self.maxZoom = maxZoom
            self.onLongPress = onLongPress
            self.onRegionChange = onRegionChange
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            ChartStyle.apply(mapStyle, detail: detail, maxZoom: maxZoom, to: style)
            FieldImage.apply(fields, opacity: fieldOpacity, to: style)
            OverlayLayers.render(overlays, on: style)
            TrackLayers.render(trackPoints, upTo: trackTime, on: style)
            viewport?.bounds = mapView.visibleCoordinateBounds
            onRegionChange?(mapView.visibleCoordinateBounds, mapView.zoomLevel)
        }

        /// Every frame while the chart moves, so overlays drawn on top move with it.
        func mapViewRegionIsChanging(_ mapView: MLNMapView) {
            viewport?.bounds = mapView.visibleCoordinateBounds
        }

        func mapView(_ mapView: MLNMapView, regionDidChangeWith reason: MLNCameraChangeReason, animated: Bool) {
            viewport?.bounds = mapView.visibleCoordinateBounds
            onRegionChange?(mapView.visibleCoordinateBounds, mapView.zoomLevel)
            let gestures: MLNCameraChangeReason = [.gesturePan, .gesturePinch, .gestureZoomIn, .gestureZoomOut,
                                                   .gestureOneFingerZoom, .gestureRotate, .gestureTilt]
            if followUser, !reason.intersection(gestures).isEmpty { scheduleRefollow(mapView) }
        }

        /// After you drag away while recording, come back to your position once you stop touching.
        private func scheduleRefollow(_ mapView: MLNMapView) {
            refollow?.cancel()
            let work = DispatchWorkItem { [weak self, weak mapView] in
                guard let self, self.followUser, let mapView, mapView.userTrackingMode != .follow else { return }
                mapView.setUserTrackingMode(.follow, animated: true, completionHandler: nil)
            }
            refollow = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.refollowDelay, execute: work)
        }

        func cancelRefollow() {
            refollow?.cancel()
            refollow = nil
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let map = gesture.view as? MLNMapView, onMapTap != nil || onWaypointTap != nil else { return }
            let point = gesture.location(in: map)
            // A waypoint within 30 pt of the tap counts as tapping it.
            if let onWaypointTap {
                let hits = overlays.route.enumerated().map { (i, p) -> (Int, CGFloat) in
                    let s = map.convert(p.coordinate, toPointTo: map)
                    return (i, hypot(s.x - point.x, s.y - point.y))
                }
                if let nearest = hits.min(by: { $0.1 < $1.1 }), nearest.1 < 30 {
                    onWaypointTap(nearest.0)
                    return
                }
            }
            onMapTap?(map.convert(point, toCoordinateFrom: map))
        }

        @objc func longPressed(_ gesture: UILongPressGestureRecognizer) {
            if gesture.state == .began { onLongPress() }
        }
    }
}
