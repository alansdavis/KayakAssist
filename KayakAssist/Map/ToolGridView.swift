import SwiftUI

/// Home-screen-style grid opened by a long press on the map, shown as a sheet:
/// swipe down or tap Done to close. Each tile turns a map element on or off; lit tiles are on.
struct ToolGridView: View {
    @Bindable var settings: MapSettings
    @Bindable var tracker: TrackService
    @Bindable var fields: FieldStore
    var onClose: () -> Void

    @State private var showSave = false
    @State private var showNewTrack = false
    @State private var trackName = ""
    @State private var showCharts = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 18), count: 4)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Map tools").font(.title2.bold())
                Spacer()
                Button("Done", action: onClose)
                    .font(.headline)
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)

            ScrollView {
                VStack(spacing: 24) {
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

                    forecastMapSection

                    trackingSection

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Map style").font(.headline)
                        HStack(spacing: 10) {
                            ForEach(MapStyle.allCases) { style in
                                tile(style.title, symbol: style.symbol, isOn: settings.mapStyle == style) {
                                    settings.mapStyle = style
                                }
                            }
                        }
                        Text(settings.mapStyle.hint).font(.footnote).foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Map detail").font(.headline)
                        Picker("Map detail", selection: $settings.detail) {
                            ForEach(ChartDetail.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Text(detailHint).font(.footnote).foregroundStyle(.secondary)
                        Button { showCharts = true } label: {
                            Label("Offline maps…", systemImage: "square.stack.3d.down.right")
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(isPresented: $showCharts) { ChartsView() }
    }

    /// Which coloured forecast layer, which model, and whether streaks move.
    private var forecastMapSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Forecast map").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(FieldLayer.allCases) { layer in
                    let on = settings.fieldLayer == layer && settings.overlays.contains(.forecastMap)
                    Button {
                        settings.fieldLayer = layer
                        settings.overlays.insert(.forecastMap)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: layer.symbol).font(.title3)
                            Text(layer.title).font(.caption2.weight(.semibold))
                                .lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(on ? Color.accentColor : Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            HStack {
                Text("Model").font(.subheadline)
                Spacer()
                Picker("Model", selection: $fields.model) {
                    ForEach(ForecastModel.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
            }
            HStack {
                Text("Layer strength").font(.subheadline)
                Slider(value: $settings.fieldOpacity, in: 0.2...1)
                Text("\(Int(settings.fieldOpacity * 100))%").font(.subheadline.monospacedDigit()).frame(width: 44, alignment: .trailing)
            }
            Toggle("Moving streaks", isOn: $settings.animateFlow).font(.subheadline)
            HStack {
                Text("Streak colour").font(.subheadline)
                Spacer()
                ForEach(StreakColor.allCases) { c in
                    Button { settings.streakColor = c } label: {
                        Circle().fill(c.color)
                            .frame(width: 26, height: 26)
                            .overlay(Circle().strokeBorder(.gray.opacity(0.5), lineWidth: 1))
                            .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 3).padding(-4)
                                .opacity(settings.streakColor == c ? 1 : 0))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(c.title)
                    .accessibilityAddTraits(settings.streakColor == c ? .isSelected : [])
                }
            }
            Group {
                if fields.isSyncing {
                    Text("Downloading the forecast map…")
                } else if let data = fields.set {
                    Text("\(data.model.title) forecast, downloaded \(data.downloaded.formatted(.relative(presentation: .named))). Streaks stay still while you record a track, to save battery.")
                } else {
                    Text("No forecast map yet. It downloads when you're online.")
                }
                if let error = fields.lastError { Text(error).foregroundStyle(.red) }
            }
            .font(.footnote).foregroundStyle(.secondary)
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
                Button { tracker.start(); settings.overlays.insert(.track) } label: {
                    Label("Start track", systemImage: "record.circle")
                }
                .buttonStyle(.borderedProminent)
            } else {
                HStack(spacing: 8) {
                    Button { tracker.continueTrack(); settings.overlays.insert(.track) } label: { Label("Continue", systemImage: "play.fill") }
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
        case .simpler: settings.mapStyle == .chart ? "Bigger text and more place names, fewer depths." : "Bigger text and simpler detail."
        case .standard: "The map's own detail for this zoom."
        case .more: settings.mapStyle == .chart ? "More depths and symbols, smaller text." : "More detail, smaller text."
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
