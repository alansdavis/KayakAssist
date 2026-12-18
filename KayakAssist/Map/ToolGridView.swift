import SwiftUI

/// Home-screen-style grid opened by a long press on the map.
/// Each tile turns a map element on or off; lit tiles are on.
struct ToolGridView: View {
    @Bindable var settings: MapSettings
    @Bindable var tracker: TrackService
    var onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var showSave = false
    @State private var showNewTrack = false
    @State private var trackName = ""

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

                trackingSection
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

    private var trackingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tracking").font(.headline)

            if tracker.isTracking {
                Button { tracker.stop() } label: {
                    Label("Stop track", systemImage: "stop.circle.fill")
                }
                .buttonStyle(.borderedProminent).tint(.red)
            } else if tracker.points.isEmpty {
                Button { tracker.start() } label: {
                    Label("Start track", systemImage: "record.circle")
                }
                .buttonStyle(.borderedProminent)
            } else {
                HStack(spacing: 8) {
                    Button { tracker.continueTrack() } label: { Label("Continue", systemImage: "play.fill") }
                        .buttonStyle(.borderedProminent)
                    Button {
                        trackName = tracker.defaultName
                        showSave = true
                    } label: { Label("Save…", systemImage: "square.and.arrow.down") }
                        .buttonStyle(.bordered)
                        .disabled(!tracker.hasUnsavedTrack)
                    Button {
                        if tracker.hasUnsavedTrack { showNewTrack = true } else { tracker.start() }
                    } label: { Label("New", systemImage: "plus") }
                        .buttonStyle(.bordered)
                }
                Text(String(format: "Stopped · %.2f nm · ", tracker.distanceNM)
                     + (tracker.hasUnsavedTrack ? "not saved" : "saved"))
                    .font(.footnote).foregroundStyle(.secondary)
            }

            HStack {
                Text("Save a point every").font(.subheadline)
                Spacer()
                Picker("Save a point every", selection: $tracker.interval) {
                    ForEach(TrackService.intervalChoices, id: \.self) { Text(Self.intervalLabel($0)).tag($0) }
                }
                .pickerStyle(.menu)
            }
            Text("Longer gaps save battery. \(tracker.savedTracks.count) saved track\(tracker.savedTracks.count == 1 ? "" : "s").")
                .font(.footnote).foregroundStyle(.secondary)

            #if targetEnvironment(simulator)
            VStack(alignment: .leading, spacing: 4) {
                Text("Simulator playback speed").font(.subheadline)
                Picker("Simulator playback speed", selection: $tracker.timeScale) {
                    Text("1×").tag(1.0)
                    Text("10×").tag(10.0)
                    Text("60×").tag(60.0)
                }
                .pickerStyle(.segmented)
                Text("Match the GPX file you're playing so speed and time read as on the water.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            #endif
        }
        .alert("Save track", isPresented: $showSave) {
            TextField("Name", text: $trackName)
            Button("Save") { tracker.saveCurrent(name: trackName) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Start a new track?", isPresented: $showNewTrack, titleVisibility: .visible) {
            Button("Save this one, then start new") {
                tracker.saveCurrent(name: tracker.defaultName)
                tracker.start()
            }
            Button("Discard this one, then start new", role: .destructive) { tracker.start() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The current track hasn't been saved.")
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
