import Charts
import SwiftUI

/// Tides tab: NOAA tide curve, highs and lows, and tidal currents for a chosen day.
struct TidesView: View {
    @Environment(TideStore.self) private var store
    @Environment(LocationService.self) private var location
    @State private var stationID: String?
    @State private var dayOffset = 0

    private var station: TideStation {
        if let stationID, let s = TideStore.tideStations.first(where: { $0.id == stationID }) { return s }
        let here = location.location.map { LatLon($0.coordinate) } ?? LatLon(ChartMapView.defaultCenter)
        return TideStore.nearestTideStation(to: here)
    }

    private var day: Date {
        Calendar.current.date(byAdding: .day, value: dayOffset, to: Calendar.current.startOfDay(for: Date())) ?? Date()
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Tide station", selection: Binding(get: { station.id }, set: { stationID = $0 })) {
                        ForEach(TideStore.tideStations) { Text($0.name).tag($0.id) }
                    }
                    Picker("Day", selection: $dayOffset) {
                        ForEach(0..<7, id: \.self) { offset in
                            Text(offset == 0 ? "Today" : Calendar.current.date(byAdding: .day, value: offset, to: Date())!
                                .formatted(.dateTime.weekday(.abbreviated)))
                            .tag(offset)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if store.tides[station.id] == nil {
                    Section {
                        Text(store.isSyncing ? "Downloading NOAA predictions…" : "No predictions yet. Connect to Wi-Fi to download them.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("Tide height (ft, MLLW)") {
                        tideChart.frame(height: 200)
                        ForEach(store.tideEvents(at: station.id, on: day), id: \.time) { e in
                            HStack {
                                Text(e.isHigh ? "High" : "Low").font(.headline).frame(width: 54, alignment: .leading)
                                Text(e.time.formatted(date: .omitted, time: .shortened))
                                Spacer()
                                Text(String(format: "%.1f ft", e.feet)).monospacedDigit()
                            }
                        }
                    }
                }

                currentsSection

                Section {
                    Button(store.isSyncing ? "Downloading…" : "Update predictions now") { Task { await store.sync() } }
                        .disabled(store.isSyncing)
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if let last = store.lastSync {
                            Text("NOAA predictions downloaded \(last.formatted(.relative(presentation: .named))). Tides cover a year ahead, currents six months; they work offline.")
                        }
                        if let error = store.lastError { Text(error).foregroundStyle(.red) }
                    }
                }
            }
            .navigationTitle("Tides & currents")
        }
    }

    private var tideChart: some View {
        let samples = stride(from: 0.0, through: 24 * 3600, by: 900).compactMap { offset -> TideSample? in
            let t = day.addingTimeInterval(offset)
            return store.height(at: station.id, t).map { TideSample(time: t, feet: $0) }
        }
        return Chart {
            ForEach(samples) { s in
                AreaMark(x: .value("Time", s.time), y: .value("Feet", s.feet))
                    .foregroundStyle(Color.blue.opacity(0.15))
                LineMark(x: .value("Time", s.time), y: .value("Feet", s.feet))
                    .foregroundStyle(Color.blue)
            }
            if dayOffset == 0 {
                RuleMark(x: .value("Now", Date())).foregroundStyle(Color.primary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { AxisValueLabel(format: .dateTime.hour()) } }
        .chartYScale(domain: tideScale)
    }

    /// The same height scale every day at a station: from its lowest low (or 0) to its highest
    /// high in the year's predictions, rounded up to 5 ft. About 0–15 ft in the midcoast,
    /// more where the range is bigger Down East.
    private var tideScale: ClosedRange<Double> {
        let events = store.tides[station.id] ?? []
        let high = events.map(\.feet).max() ?? 12
        let low = events.map(\.feet).min() ?? 0
        let top = (high / 5).rounded(.up) * 5
        let bottom = low < 0 ? (low / 1).rounded(.down) : 0
        return bottom...max(top, 5)
    }

    private var currentsSection: some View {
        Section {
            ForEach(TideStore.currentStations) { cs in
                let events = store.currentEvents(at: cs.id, on: day)
                if !events.isEmpty {
                    DisclosureGroup(cs.name) {
                        ForEach(events, id: \.time) { e in
                            HStack {
                                Text(e.kind == .slack ? "Slack" : e.kind == .flood ? "Max flood" : "Max ebb")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(e.kind == .slack ? .green : .primary)
                                Spacer()
                                if e.kind != .slack {
                                    Text(String(format: "%.1f kt %03.0f°", abs(e.knots),
                                                e.knots >= 0 ? e.floodDirection : e.ebbDirection))
                                        .monospacedDigit().foregroundStyle(.secondary)
                                }
                                Text(e.time.formatted(date: .omitted, time: .shortened)).monospacedDigit()
                            }
                        }
                    }
                }
            }
        } header: {
            Text("Tidal currents")
        } footer: {
            Text("NOAA has no current predictions inside Muscongus Sound (weak and variable); these are the nearest stations.")
        }
    }
}

private struct TideSample: Identifiable {
    let time: Date
    let feet: Double
    var id: Date { time }
}
