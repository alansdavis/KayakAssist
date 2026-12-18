import SwiftUI

/// Home screen: NOAA chart at your position. Long press the chart for the tool grid
/// (timeline, zoom buttons, overlays). The timeline footer can be hidden there.
struct MapHomeView: View {
    @Environment(TimeCursor.self) private var time
    @Environment(LocationService.self) private var location
    @Environment(NetworkMonitor.self) private var network
    @State private var settings = MapSettings()
    @State private var controller = MapController()
    @State private var showTools = false

    var body: some View {
        ZStack(alignment: .bottom) {
            ChartMapView(controller: controller, detail: settings.detail, online: network.isOnline,
                         onLongPress: { showTools = true })
                .ignoresSafeArea(edges: .top)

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
                ToolGridView(settings: settings) { showTools = false }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeOut(duration: 0.2), value: showTools)
        .sensoryFeedback(.impact(weight: .medium), trigger: showTools) { _, open in open }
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
                Text(time.selected, format: .dateTime.weekday().hour())
                    .font(.title3.bold())
                Spacer()
                Button { time.step(hours: 1) } label: {
                    Image(systemName: "chevron.right").frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("One hour later")
            }
            Button("Jump to now") { time.jumpToNow() }
                .font(.footnote)
        }
        .padding()
        .background(.regularMaterial, in: .rect(cornerRadius: 18))
        .padding(.horizontal, 8)
    }
}
