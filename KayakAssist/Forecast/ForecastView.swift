import Charts
import SwiftUI

/// Forecast tab: weather detail for the next 24 hours where you are, from the NWS grid
/// forecast saved on the phone. Links to the NWS marine forecast.
struct ForecastView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(FieldStore.self) private var fields
    @Environment(LocationService.self) private var location
    @State private var selected = 0

    private var here: LatLon { location.location.map { LatLon($0.coordinate) } ?? LatLon(ChartMapView.defaultCenter) }

    /// The next 24 hours, starting with the current hour.
    private var hours: [(time: Date, s: WeatherSummary)] {
        let start = Calendar.current.dateInterval(of: .hour, for: Date())?.start ?? Date()
        return (0..<24).compactMap { n in
            let t = start.addingTimeInterval(Double(n) * 3600)
            return store.summary(near: here, at: t).map { (time: t, s: $0) }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    let hours = self.hours
                    if hours.isEmpty {
                        empty
                    } else {
                        let i = min(selected, hours.count - 1)
                        HeroCard(time: hours[i].time, s: hours[i].s, isNow: i == 0)
                        if let storm = stormWindow(hours) { StormBanner(window: storm) }
                        HourStrip(hours: hours, selected: $selected)
                        WindChart(hours: hours, selected: hours[i].time)
                        VisibilityRainChart(hours: hours, selected: hours[i].time)
                        todaysMarine
                        if let water = hours[i].s.waterF, water < 60 { WaterNote(waterF: water) }
                    }

                    if let error = store.lastError ?? fields.lastError {
                        Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Weather")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { SavedBadge(saved: savedAt, updating: store.isSyncing || fields.isSyncing) }
            }
            // Pull down: refresh the NWS forecast, the marine forecast and the forecast map.
            .refreshable {
                await store.sync()
                await fields.sync()
            }
        }
    }

    @AppStorage("marineZone") private var zoneCode = "ANZ152"

    /// Today's period of the NWS marine forecast for your zone, with a way to see the rest.
    @ViewBuilder private var todaysMarine: some View {
        let zone = MarineZone.all.first { $0.code == zoneCode } ?? MarineZone.all[0]
        if let text = store.marineText, let forecast = CWFParser.zone(zone, in: text), let today = forecast.periods.first {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Marine forecast").font(.headline)
                    Spacer()
                    NavigationLink("View all") { MarineForecastView() }
                        .font(.subheadline.weight(.semibold))
                }
                Text("\(zone.code) · \(zone.name)").font(.caption).foregroundStyle(.secondary)
                ForEach(forecast.advisories, id: \.self) { a in
                    Label(a, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(red: 0.48, green: 0.29, blue: 0.02))
                        .fixedSize(horizontal: false, vertical: true)
                }
                PeriodCard(period: today)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
            }
            .padding(14)
            .background(.background, in: .rect(cornerRadius: 16))
        }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "cloud.sun").font(.largeTitle).foregroundStyle(.secondary)
            Text(store.isSyncing ? "Downloading the NWS forecast…" : "No forecast saved yet. Connect and pull down to download it.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    /// When the forecasts on the phone were last updated: the older of the NWS and map downloads.
    private var savedAt: Date? {
        [store.lastSync, fields.data?.downloaded].compactMap { $0 }.min()
    }

    /// First and last thunder hour in the next 24.
    private func stormWindow(_ hours: [(time: Date, s: WeatherSummary)]) -> (start: Date, end: Date, chance: Double)? {
        let stormy = hours.filter { ($0.s.thunderChance ?? 0) >= 10 }
        guard let first = stormy.first, let last = stormy.last else { return nil }
        return (first.time, last.time.addingTimeInterval(3600), stormy.compactMap(\.s.thunderChance).max() ?? 0)
    }
}

// MARK: - Saved badge

/// "Saved 7:32 AM": green when fresh, yellow when over 4 hours old, red over 8.
private struct SavedBadge: View {
    let saved: Date?
    let updating: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let age = saved.map { context.date.timeIntervalSince($0) } ?? .infinity
            let (fg, bg): (Color, Color) = age > 8 * 3600 ? (.white, .red)
                : age > 4 * 3600 ? (.black, .yellow) : (.green, .clear)
            Label(text, systemImage: updating ? "arrow.triangle.2.circlepath" : age > 4 * 3600 ? "exclamationmark.icloud" : "checkmark.icloud")
                .labelStyle(.titleAndIcon)
                .font(.caption.weight(.bold))
                .foregroundStyle(fg)
                .padding(.horizontal, bg == .clear ? 0 : 8).padding(.vertical, 3)
                .background(bg, in: .capsule)
                .accessibilityLabel(updating ? "Updating forecasts" : "Forecasts \(text)" + (age > 8 * 3600 ? ", over 8 hours old" : age > 4 * 3600 ? ", over 4 hours old" : ""))
        }
    }

    private var text: String {
        if updating { return "Updating…" }
        guard let saved else { return "Not saved yet" }
        let time = saved.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(saved) ? "Saved \(time)"
            : "Saved \(saved.formatted(.dateTime.month(.abbreviated).day())), \(time)"
    }
}

// MARK: - Hero card

private struct HeroCard: View {
    let time: Date
    let s: WeatherSummary
    let isNow: Bool

    var body: some View {
        let kind = WeatherKind(s, at: time)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(time.formatted(date: .omitted, time: .shortened) + (isNow ? " · now" : ""))
                Spacer()
                Label(kind.sky, systemImage: kind.symbol)
            }
            .font(.subheadline.weight(.semibold))
            .opacity(0.92)

            HStack(spacing: 16) {
                WindDial(toward: s.windFrom.map { ($0 + 180).truncatingRemainder(dividingBy: 360) })
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(s.windKnots.map { String(format: "%.0f", $0) } ?? "—")
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                        Text("kt").font(.title3.weight(.semibold))
                    }
                    Text("from the \(s.windFromName)" + (s.gustKnots.map { String(format: " · gusts %.0f", $0) } ?? ""))
                        .font(.subheadline.weight(.semibold))
                }
            }

            HStack(spacing: 6) {
                Tile(label: "VIS", value: s.visibilityText)
                Tile(label: "RAIN", value: s.rainChance.map { "\(Int($0))%" } ?? "—")
                Tile(label: "AIR", value: s.airF.map { "\(Int($0.rounded()))°" } ?? "—")
                Tile(label: "WATER", value: s.waterF.map { "\(Int($0.rounded()))°" } ?? "—")
            }

            Text(s.kayakRead)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(.black.opacity(0.16), in: .rect(cornerRadius: 10))
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(kind.gradient, in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
}

private struct WindDial: View {
    /// Direction the wind blows toward, degrees true.
    let toward: Double?

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.35), lineWidth: 2)
            Text("N").font(.caption2.weight(.bold)).opacity(0.8).frame(maxHeight: .infinity, alignment: .top).padding(.top, 3)
            if let toward {
                Image(systemName: "location.north.fill")
                    .font(.system(size: 30))
                    .rotationEffect(.degrees(toward))
            }
        }
        .frame(width: 84, height: 84)
        .accessibilityHidden(true)
    }
}

private struct Tile: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(label).font(.caption2.weight(.bold)).opacity(0.85)
            Text(value).font(.callout.weight(.heavy)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(.white.opacity(0.15), in: .rect(cornerRadius: 10))
    }
}

// MARK: - Alerts and notes

private struct StormBanner: View {
    let window: (start: Date, end: Date, chance: Double)

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "bolt.fill").foregroundStyle(.purple)
            Text("**Thunderstorms possible \(window.start.formatted(date: .omitted, time: .shortened))–\(window.end.formatted(date: .omitted, time: .shortened))** (up to \(Int(window.chance))%). Plan to be off open water by \(window.start.addingTimeInterval(-1800).formatted(date: .omitted, time: .shortened)).")
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.purple.opacity(0.12), in: .rect(cornerRadius: 14))
        .accessibilityAddTraits(.isHeader)
    }
}

private struct WaterNote: View {
    let waterF: Double

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "thermometer.medium").font(.title2).foregroundStyle(.teal)
            Text("**Water \(Int(waterF.rounded()))°F at Rockland.** Dress for immersion, not air temperature: dry suit or thick wetsuit.")
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.teal.opacity(0.12), in: .rect(cornerRadius: 14))
    }
}

// MARK: - Hour strip

private struct HourStrip: View {
    let hours: [(time: Date, s: WeatherSummary)]
    @Binding var selected: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Hour by hour").font(.headline)
                Spacer()
                Text("Tap an hour").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(hours.indices, id: \.self) { n in
                        let h = hours[n]
                        let kind = WeatherKind(h.s, at: h.time)
                        Button { selected = n } label: {
                            VStack(spacing: 4) {
                                Text(h.time.formatted(.dateTime.hour())).font(.caption2.weight(.bold))
                                Image(systemName: kind.symbol).symbolRenderingMode(.multicolor)
                                    .foregroundStyle(kind.symbolColor).font(.title3)
                                Image(systemName: "location.north.fill").font(.caption)
                                    .foregroundStyle(.orange)
                                    .rotationEffect(.degrees(((h.s.windFrom ?? 0) + 180).truncatingRemainder(dividingBy: 360)))
                                    .opacity(h.s.windFrom == nil ? 0 : 1)
                                Text(h.s.windKnots.map { String(format: "%.0f", $0) } ?? "—").font(.subheadline.weight(.heavy))
                                Text("\(Int(h.s.rainChance ?? 0))%").font(.caption2.weight(.semibold)).foregroundStyle(.blue)
                            }
                            .frame(width: 52)
                            .padding(.vertical, 6)
                            .background(n == selected ? Color.accentColor.opacity(0.12) : .clear, in: .rect(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12)
                                .stroke(n == selected ? Color.primary : Color.secondary.opacity(0.15), lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(h.time.formatted(.dateTime.hour())): \(kind.sky), wind \(Int(h.s.windKnots ?? 0)) knots, rain \(Int(h.s.rainChance ?? 0)) percent")
                    }
                }
                .padding(.horizontal, 10)
            }
        }
        .padding(.vertical, 10)
        .background(.background, in: .rect(cornerRadius: 16))
    }
}

// MARK: - Charts

private struct WindChart: View {
    let hours: [(time: Date, s: WeatherSummary)]
    let selected: Date

    var body: some View {
        ChartCard(title: "Wind & gusts", note: "kt") {
            Chart {
                RuleMark(y: .value("Breezy", 15))
                    .foregroundStyle(.orange.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading) { Text("15 kt").font(.caption2).foregroundStyle(.orange) }
                ForEach(hours.indices, id: \.self) { n in
                    if let w = hours[n].s.windKnots {
                        AreaMark(x: .value("Time", hours[n].time), y: .value("Wind", w))
                            .foregroundStyle(Color.orange.opacity(0.15))
                        LineMark(x: .value("Time", hours[n].time), y: .value("Wind", w), series: .value("Series", "Wind"))
                            .foregroundStyle(Color(red: 0.76, green: 0.25, blue: 0.05))
                            .lineStyle(StrokeStyle(lineWidth: 2.5))
                    }
                    if let g = hours[n].s.gustKnots {
                        LineMark(x: .value("Time", hours[n].time), y: .value("Gust", g), series: .value("Series", "Gusts"))
                            .foregroundStyle(Color.orange.opacity(0.55))
                    }
                }
                RuleMark(x: .value("Selected", selected)).foregroundStyle(Color.primary)
            }
            .chartYScale(domain: 0...max(25, (hours.compactMap(\.s.gustKnots).max() ?? 0) + 3))
            .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { AxisValueLabel(format: .dateTime.hour()) } }
        }
    }
}

private struct VisibilityRainChart: View {
    let hours: [(time: Date, s: WeatherSummary)]
    let selected: Date

    var body: some View {
        ChartCard(title: "Visibility & rain", note: "line = visibility, bars = rain") {
            Chart {
                if let first = hours.first?.time, let last = hours.last?.time {
                    RectangleMark(xStart: .value("Start", first), xEnd: .value("End", last),
                                  yStart: .value("Low", 0), yEnd: .value("Fog", 10))
                        .foregroundStyle(Color.gray.opacity(0.2))
                }
                ForEach(hours.indices, id: \.self) { n in
                    BarMark(x: .value("Time", hours[n].time, unit: .hour), y: .value("Rain %", hours[n].s.rainChance ?? 0))
                        .foregroundStyle(Color.blue.opacity(0.5))
                    if let v = hours[n].s.visibilityNM {
                        // Visibility in nm × 10 shares the 0–100 scale with rain chance.
                        LineMark(x: .value("Time", hours[n].time), y: .value("Visibility", min(v, 10) * 10))
                            .foregroundStyle(Color(white: 0.25))
                            .lineStyle(StrokeStyle(lineWidth: 2.5))
                    }
                }
                RuleMark(x: .value("Selected", selected)).foregroundStyle(Color.primary)
            }
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(values: [0, 50, 100]) { v in
                    AxisGridLine()
                    AxisValueLabel { Text("\(v.as(Int.self) ?? 0)% · \((v.as(Int.self) ?? 0) / 10) nm").font(.caption2) }
                }
            }
            .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { AxisValueLabel(format: .dateTime.hour()) } }
        }
    }
}

private struct ChartCard<Content: View>: View {
    let title: String
    let note: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            content.frame(minHeight: 120)
        }
        .padding(14)
        .background(.background, in: .rect(cornerRadius: 16))
    }
}
