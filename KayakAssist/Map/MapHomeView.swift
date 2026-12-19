import MapLibre
import SwiftUI

/// Home screen: NOAA chart at your position. Long press the chart for the tool grid
/// (timeline, zoom buttons, overlays, tracking). The timeline starts hidden.
struct MapHomeView: View {
    @Environment(TimeCursor.self) private var time
    @Environment(LocationService.self) private var location
    @Environment(NetworkMonitor.self) private var network
    @Environment(TrackService.self) private var tracker
    @Environment(RouteStore.self) private var routes
    @Environment(TideStore.self) private var tideStore
    @Environment(WeatherStore.self) private var weather
    @Environment(FieldStore.self) private var fields
    @State private var settings = MapSettings()
    @State private var controller = MapController()
    @State private var showTools = false
    @State private var fieldImages: [FieldImage] = []
    @State private var visibleBounds: MLNCoordinateBounds?
    @State private var viewport = LiveViewport()
    @State private var readoutAt: LatLon?

    var body: some View {
        ZStack(alignment: .bottom) {
            ChartMapView(controller: controller, detail: settings.detail, mapStyle: settings.mapStyle,
                         online: network.isOnline,
                         onLongPress: { showTools = true },
                         onRegionChange: { bounds, _ in visibleBounds = bounds },
                         viewport: viewport,
                         trackPoints: showsTrack ? tracker.points : [],
                         trackTime: settings.showTimeline ? time.selected : nil,
                         followUser: tracker.isTracking,
                         overlays: overlays,
                         fields: showsField ? fieldImages : [],
                         fieldOpacity: settings.fieldOpacity,
                         onMapTap: { readoutAt = readoutAt == nil ? LatLon($0) : nil })
                .overlay { streaks }
                .ignoresSafeArea(edges: .top)
                .overlay(alignment: .top) {
                    VStack(spacing: 6) {
                        if tracker.isTracking || (showsTrack && !tracker.points.isEmpty) { trackChip }
                        if tracker.isTracking, routes.active != nil { progressChip }
                        if settings.overlays.contains(.tide) { tideChip }
                        if settings.overlays.contains(.weather) { weatherChip }
                        if let readoutAt { PointReadout(at: readoutAt, time: overlayTime) { self.readoutAt = nil } }
                    }
                }

            VStack(spacing: 10) {
                if settings.showZoomButtons {
                    HStack {
                        Spacer()
                        zoomButtons
                    }
                    .padding(.horizontal, 12)
                    .transition(.opacity)
                }
                if showsField, let set = fields.set {
                    FieldLegend(layer: settings.fieldLayer, model: set.model, opacity: settings.fieldOpacity)
                        .padding(.horizontal, 12)
                }
                if settings.showTimeline {
                    timeline
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.bottom, 8)
            .animation(.snappy, value: settings.showTimeline)
            .animation(.snappy, value: settings.showZoomButtons)
        }
        .task(id: fieldKey) { await renderField() }
        .sheet(isPresented: $showTools) {
            ToolGridView(settings: settings, tracker: tracker, fields: fields) { showTools = false }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.regularMaterial)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: showTools) { _, open in open }
    }

    private var showsTrack: Bool { settings.overlays.contains(.track) }

    // MARK: - Forecast map layer

    private var showsField: Bool { settings.overlays.contains(.forecastMap) }

    /// Changes when the picture needs redrawing: layer, data, or the time (10-minute steps).
    private var fieldKey: String {
        guard showsField, let set = fields.set else { return "off" }
        return "\(settings.fieldLayer.rawValue)-\(set.model.rawValue)-\(set.downloaded.timeIntervalSince1970)-\(Int(overlayTime.timeIntervalSince1970 / 600))"
    }

    private func renderField() async {
        guard showsField, fields.set != nil else { fieldImages = []; return }
        let layer = settings.fieldLayer, at = overlayTime
        let regional = fields.regional, local = fields.data
        fieldImages = await Task.detached(priority: .userInitiated) {
            [regional.flatMap { FieldImage.render(layer, data: $0, time: at, slot: 0, feather: false) },
             local.flatMap { FieldImage.render(layer, data: $0, time: at, slot: 1, feather: regional != nil) }]
                .compactMap { $0 }
        }.value
    }

    @ViewBuilder private var streaks: some View {
        if showsField, let set = fields.set, let flow = settings.fieldLayer.streaks {
            FlowStreaksView(data: set, speed: flow.speed, direction: flow.direction, time: overlayTime,
                            viewport: viewport, animated: settings.animateFlow && !tracker.isTracking,
                            color: settings.streakColor.color)
        }
    }

    /// Distance, time and average speed for the current track.
    private var trackChip: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            HStack(spacing: 10) {
                if tracker.isTracking {
                    Image(systemName: "record.circle").foregroundStyle(.red)
                        .accessibilityLabel("Recording")
                }
                Text(String(format: "%.2f nm", tracker.distanceNM))
                Text(Duration.seconds(tracker.movingTime).formatted(.time(pattern: .hourMinute)))
                    .accessibilityLabel("Moving time")
                if tracker.isTracking, let now = tracker.currentKnots {
                    Text(String(format: "%.1f kt", now))
                }
                if tracker.isTracking, let heading = tracker.currentHeading {
                    Text(String(format: "%03.0f°M", Nav.magnetic(heading)))
                        .accessibilityLabel("Heading")
                }
                Text(String(format: "%.1f avg", tracker.movingKnots))
                    .accessibilityLabel("Moving average speed")
            }
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.regularMaterial, in: .capsule)
            .padding(.top, 4)
        }
    }

    // MARK: - Route progress

    /// Your current position: latest track point, else the phone's location.
    private var currentPosition: LatLon? {
        if let last = tracker.points.last { return LatLon(last.coordinate) }
        return location.location.map { LatLon($0.coordinate) }
    }

    /// Speed used for predictions: your moving average, else the route's planned speed.
    private var predictionKnots: Double {
        tracker.movingKnots > 0.5 ? tracker.movingKnots : (routes.active?.speedKnots ?? 3)
    }

    /// The time overlays show: the timeline's time when it's on, otherwise now.
    private var overlayTime: Date { settings.showTimeline ? time.selected : Date() }

    private var tideChip: some View {
        let station = TideStore.nearestTideStation(to: currentPosition ?? LatLon(ChartMapView.defaultCenter))
        return Group {
            if let feet = tideStore.height(at: station.id, overlayTime) {
                let rising = tideStore.isRising(at: station.id, overlayTime) ?? true
                Label(String(format: "%.1f ft %@ · %@", feet, rising ? "rising" : "falling", station.name),
                      systemImage: rising ? "arrow.up.right" : "arrow.down.right")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(.regularMaterial, in: .capsule)
            }
        }
    }

    /// Weather summary for your area at the overlay time.
    private var weatherChip: some View {
        Group {
            if let s = weather.summary(near: currentPosition ?? LatLon(ChartMapView.defaultCenter), at: overlayTime) {
                HStack(spacing: 10) {
                    if let v = s.visibilityNM {
                        Label(s.hasFog ? String(format: "Fog %.1f nm", v) : String(format: "Vis %.0f nm", min(v, 10)),
                              systemImage: s.hasFog ? "cloud.fog.fill" : "eye")
                    }
                    if let r = s.rainChance { Label("\(Int(r))%", systemImage: "cloud.rain") }
                    if let t = s.thunderChance, t >= 10 {
                        Label("\(Int(t))%", systemImage: "cloud.bolt.fill").foregroundStyle(.purple)
                    }
                    if let a = s.airF { Text("Air \(Int(a.rounded()))°") }
                    if let w = s.waterF { Text("Water \(Int(w.rounded()))°") }
                }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.regularMaterial, in: .capsule)
                if !s.isGoodToGo {
                    Text(s.kayakRead)
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.regularMaterial, in: .capsule)
                }
            }
        }
    }

    private var overlays: MapOverlays {
        var o = MapOverlays()
        if settings.overlays.contains(.weather) { o.shades = weather.shades(at: overlayTime) }
        if settings.overlays.contains(.current) {
            o.arrows += TideStore.currentStations.compactMap { cs in
                guard let c = tideStore.current(at: cs.id, overlayTime), abs(c.knots) >= 0.1 else { return nil }
                return MapArrow(at: cs.position, toward: c.toward, knots: abs(c.knots) * 6, kind: .current)
            }
        }
        guard let route = routes.active else { return o }
        if settings.overlays.contains(.route) {
            o.route = route.points
            if settings.showTimeline { o.plannedMarker = RouteProgress.plannedPosition(route, at: time.selected) }
        }
        if settings.overlays.contains(.predicted), let here = currentPosition {
            let path = RouteProgress.predictedPath(route, from: here)
            o.predicted = path
            if settings.showTimeline {
                o.predictedMarker = RouteProgress.predictedPosition(path: path, now: Date(),
                                                                    speedKnots: predictionKnots, at: time.selected)
            }
        }
        return o
    }

    /// Ahead / behind plan, distance off route and ETA.
    private var progressChip: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if let route = routes.active, let here = currentPosition,
               let report = RouteProgress.report(route, current: here, now: context.date, speedKnots: predictionKnots) {
                HStack(spacing: 10) {
                    let minutes = Int(report.aheadMinutes.rounded())
                    Text(minutes == 0 ? "On plan" : minutes > 0 ? "\(minutes) min ahead" : "\(-minutes) min behind")
                        .foregroundStyle(minutes >= 0 ? Color(RouteColors.planned) : Color(RouteColors.predicted))
                    if report.offRouteNM >= 0.05 {
                        Text(String(format: "%.2f nm off", report.offRouteNM))
                    }
                    Text("ETA \(report.eta.formatted(date: .omitted, time: .shortened))")
                }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.regularMaterial, in: .capsule)
            }
        }
    }

    private var zoomButtons: some View {
        VStack(spacing: 0) {
            mapButton("plus", label: "Zoom in") { controller.zoom(by: 0.5) }
            Divider().frame(width: 44)
            mapButton("minus", label: "Zoom out") { controller.zoom(by: -0.5) }
            Divider().frame(width: 44)
            mapButton("location.fill", label: "Center on my position") {
                location.start()
                controller.locate(fallback: location.location)
            }
        }
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
    }

    private func mapButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 48, height: 48)
        }
        .accessibilityLabel(label)
    }

    private var timeline: some View {
        VStack(spacing: 8) {
            HStack {
                Button { time.step(hours: -1) } label: {
                    Image(systemName: "chevron.left").frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("One hour earlier")
                Spacer()
                Text(time.selected, format: .dateTime.weekday().hour().minute())
                    .font(.title3.bold())
                Spacer()
                Button { time.step(hours: 1) } label: {
                    Image(systemName: "chevron.right").frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("One hour later")
            }
            Slider(value: Binding(
                get: { time.selected.timeIntervalSince(time.today.lowerBound) },
                set: { time.set(time.today.lowerBound.addingTimeInterval($0)) }
            ), in: 0...(24 * 3600), step: 60)
            .accessibilityLabel("Time of day")
            .accessibilityValue(time.selected.formatted(date: .omitted, time: .shortened))
            HStack(spacing: 16) {
                Button("−15 min") { time.step(minutes: -15) }
                Button("Now") { time.jumpToNow() }
                Button("+15 min") { time.step(minutes: 15) }
            }
            .font(.footnote.weight(.semibold))
            if showsTrack, let first = tracker.points.first {
                Text(time.selected < first.time
                     ? "Before your track started at \(first.time.formatted(date: .omitted, time: .shortened))."
                     : "Track shown up to this time; the ring marks where you were.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.regularMaterial, in: .rect(cornerRadius: 18))
        .padding(.horizontal, 8)
    }
}
