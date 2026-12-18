import SwiftUI

/// Forecast tab: next 24 hours where you are, and the NWS coastal waters forecast text.
struct ForecastView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(LocationService.self) private var location

    private var here: LatLon { location.location.map { LatLon($0.coordinate) } ?? LatLon(ChartMapView.defaultCenter) }

    var body: some View {
        NavigationStack {
            List {
                if store.cells.isEmpty {
                    Section {
                        Text(store.isSyncing ? "Downloading the NWS forecast…" : "No forecast yet. Connect to download it.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("Next 24 hours, near you") {
                        ForEach(0..<24, id: \.self) { offset in
                            let t = Date().addingTimeInterval(Double(offset) * 3600)
                            if let s = store.summary(near: here, at: t) {
                                HourRow(time: t, s: s)
                            }
                        }
                    }
                }

                Section {
                    if let text = store.marineText {
                        Text(text)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                    } else {
                        Text("Not downloaded yet.").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("NWS coastal waters forecast")
                } footer: {
                    if let issued = store.marineIssued {
                        Text("Issued \(issued.formatted(date: .abbreviated, time: .shortened)) by NWS Gray, ME.")
                    }
                }

                Section {
                    Button(store.isSyncing ? "Downloading…" : "Update forecast now") { Task { await store.sync() } }
                        .disabled(store.isSyncing)
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if let last = store.lastSync {
                            Text("Downloaded \(last.formatted(.relative(presentation: .named))). It stays on the phone for use offline; check its age before you launch.")
                        }
                        if let error = store.lastError { Text(error).foregroundStyle(.red) }
                    }
                }
            }
            .navigationTitle("Forecast")
        }
    }
}

private struct HourRow: View {
    let time: Date
    let s: WeatherSummary

    var body: some View {
        HStack(spacing: 10) {
            Text(time.formatted(.dateTime.hour())).frame(width: 48, alignment: .leading).monospacedDigit()
            if let kt = s.windKnots {
                Text(String(format: "%@ %.0f", compass(s.windFrom), kt) + (s.gustKnots.map { String(format: " g%.0f", $0) } ?? "") + " kt")
                    .frame(width: 104, alignment: .leading)
            }
            Spacer()
            if s.hasFog, let v = s.visibilityNM { Label(String(format: "%.1f nm", v), systemImage: "cloud.fog") }
            if let r = s.rainChance, r >= 30 { Label("\(Int(r))%", systemImage: "cloud.rain") }
            if let t = s.thunderChance, t >= 10 {
                Label("\(Int(t))%", systemImage: "cloud.bolt").foregroundStyle(.purple)
            }
            if let f = s.airF { Text("\(Int(f.rounded()))°") }
        }
        .font(.subheadline.monospacedDigit())
        .labelStyle(.titleAndIcon)
    }

    private func compass(_ deg: Double?) -> String {
        guard let deg else { return "" }
        let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        return names[Int((deg + 22.5) / 45) % 8]
    }
}
