import SwiftUI

/// Tap anywhere on the chart: the forecast at that spot and time, like PredictWind's popup.
struct PointReadout: View {
    @Environment(FieldStore.self) private var fields
    let at: LatLon
    let time: Date
    let onClose: () -> Void

    var body: some View {
        let d = fields.data
        func v(_ k: FieldKind) -> Double? { d?.value(k, at: at, time: time) }
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let wind = v(.wind) {
                    Label(String(format: "%.0f kt", wind) + (v(.gust).map { String(format: ", gusts %.0f", $0) } ?? ""),
                          systemImage: "wind")
                }
                if let dir = v(.windDir) {
                    Label(String(format: "from %03.0f° true (%@)", dir, WeatherSummary.compassName(dir)), systemImage: "location.north.line")
                }
                if let waves = v(.waves) {
                    Label(String(format: "Waves %.1f ft", waves), systemImage: "water.waves")
                }
                HStack(spacing: 12) {
                    if let cloud = v(.cloud) { Label(String(format: "%.0f%%", cloud), systemImage: "cloud") }
                    if let air = v(.air) { Label(String(format: "%.0f°", air), systemImage: "thermometer.medium") }
                    if let sea = v(.seaTemp) { Label(String(format: "sea %.0f°", sea), systemImage: "thermometer.and.liquid.waves") }
                }
                Text(EmergencyView.ddm(at.lat, isLat: true) + "  " + EmergencyView.ddm(at.lon, isLat: false))
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                if d == nil || !(d?.contains(at) ?? false) {
                    Text("No forecast map here yet.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .font(.subheadline.weight(.semibold).monospacedDigit())
            Button(action: onClose) {
                Image(systemName: "xmark").font(.subheadline.weight(.bold)).frame(width: 32, height: 32)
            }
            .accessibilityLabel("Close")
        }
        .padding(12)
        .background(.regularMaterial, in: .rect(cornerRadius: 14))
        .padding(.horizontal, 12)
    }
}
