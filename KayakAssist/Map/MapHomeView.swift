import SwiftUI

/// Home screen: NOAA chart at your position. Long press the chart for the tool grid
/// (timeline, zoom buttons, overlays, tracking). The timeline starts hidden.
struct MapHomeView: View {
    @Environment(TimeCursor.self) private var time
    @Environment(LocationService.self) private var location
    @Environment(NetworkMonitor.self) private var network
    @Environment(TrackService.self) private var tracker
    @State private var settings = MapSettings()
    @State private var controller = MapController()
    @State private var showTools = false

    var body: some View {
        ZStack(alignment: .bottom) {
            ChartMapView(controller: controller, detail: settings.detail, online: network.isOnline,
                         onLongPress: { showTools = true },
                         track: showsTrack ? tracker.points.map(\.coordinate) : [],
                         trackMarker: showsTrack && settings.showTimeline ? tracker.position(at: time.selected) : nil)
                .ignoresSafeArea(edges: .top)
                .overlay(alignment: .top) {
                    if tracker.isTracking || (showsTrack && !tracker.points.isEmpty) { trackChip }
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
                if settings.showTimeline {
                    timeline
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.bottom, 8)
            .animation(.snappy, value: settings.showTimeline)
            .animation(.snappy, value: settings.showZoomButtons)

            if showTools {
                ToolGridView(settings: settings, tracker: tracker) { showTools = false }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeOut(duration: 0.2), value: showTools)
        .sensoryFeedback(.impact(weight: .medium), trigger: showTools) { _, open in open }
    }

    private var showsTrack: Bool { settings.overlays.contains(.track) }

    /// Distance, time and average speed for the current track.
    private var trackChip: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            HStack(spacing: 10) {
                if tracker.isTracking {
                    Image(systemName: "record.circle").foregroundStyle(.red)
                        .accessibilityLabel("Recording")
                }
                Text(String(format: "%.2f nm", tracker.distanceNM))
                Text(Duration.seconds(tracker.elapsed).formatted(.time(pattern: .hourMinute)))
                Text(String(format: "%.1f kt avg", tracker.averageKnots))
            }
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.regularMaterial, in: .capsule)
            .padding(.top, 4)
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
            HStack(spacing: 16) {
                Button("−15 min") { time.step(minutes: -15) }
                Button("Now") { time.jumpToNow() }
                Button("+15 min") { time.step(minutes: 15) }
            }
            .font(.footnote.weight(.semibold))
            if showsTrack, tracker.position(at: time.selected) != nil {
                Text("Your position at this time is marked on the track.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.regularMaterial, in: .rect(cornerRadius: 18))
        .padding(.horizontal, 8)
    }
}
