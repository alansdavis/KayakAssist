import SwiftUI

/// Home-screen-style grid opened by a long press on the map.
/// Each tile turns a map element on or off; lit tiles are on.
struct ToolGridView: View {
    @Bindable var settings: MapSettings
    @Bindable var tracker: TrackService
    var onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 18), count: 4)

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityLabel("Close tools")
                .accessibilityAddTraits(.isButton)

            ScrollView {
            VStack(spacing: 24) {
                Text("Map tools").font(.title2.bold())

                LazyVGrid(columns: columns, spacing: 22) {
                    tile("Timeline", symbol: "clock", isOn: settings.showTimeline) {
                        settings.showTimeline.toggle()
                    }
                    tile("Zoom", symbol: "plus.magnifyingglass", isOn: settings.showZoomButtons) {
                        settings.showZoomButtons.toggle()
                    }
                    ForEach(Overlay.allCases) { overlay in
                        tile(overlay.title, symbol: overlay.symbol, isOn: settings.overlays.contains(overlay)) {
                            settings.toggle(overlay)
                        }
                    }
                }
                .padding(.horizontal, 24)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Tracking").font(.headline)
                    HStack {
                        Button {
                            if tracker.isTracking { tracker.stop() } else { tracker.start() }
                        } label: {
                            Label(tracker.isTracking ? "Stop track" : "Start track",
                                  systemImage: tracker.isTracking ? "stop.circle.fill" : "record.circle")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(tracker.isTracking ? .red : .accentColor)
                        Spacer()
                        Picker("Save a point every", selection: $tracker.interval) {
                            ForEach(TrackService.intervalChoices, id: \.self) { Text(Self.intervalLabel($0)).tag($0) }
                        }
                        .pickerStyle(.menu)
                    }
                    Text("Saves your position every \(Self.intervalLabel(tracker.interval)). Longer gaps save battery.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Chart detail").font(.headline)
                    Picker("Chart detail", selection: $settings.detail) {
                        ForEach(ChartDetail.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(detailHint).font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)

                Button("Done", action: onClose)
                    .font(.headline)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .padding(.vertical, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scaleEffect(appeared || reduceMotion ? 1 : 0.85)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.75)) { appeared = true }
        }
    }

    static func intervalLabel(_ seconds: TimeInterval) -> String {
        seconds < 60 ? "\(Int(seconds)) sec" : "\(Int(seconds / 60)) min"
    }

    private var detailHint: String {
        switch settings.detail {
        case .simpler: "Bigger text and more place names, fewer depths."
        case .standard: "NOAA's own detail for this zoom."
        case .more: "More depths and symbols, smaller text."
        }
    }

    private func tile(_ title: String, symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 64, height: 64)
                    .foregroundStyle(isOn ? Color.white : Color.primary)
                    .background(isOn ? Color.accentColor : Color(.secondarySystemBackground),
                                in: .rect(cornerRadius: 16))
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .sensoryFeedback(.selection, trigger: isOn)
    }
}
