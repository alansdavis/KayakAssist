import SwiftUI

/// NWS Coastal Waters Forecast for a chosen zone: plain-language summary, the original
/// text, and the last three days of forecast vs. what the buoy measured.
struct MarineForecastView: View {
    @Environment(WeatherStore.self) private var store
    @AppStorage("marineZone") private var zoneCode = "ANZ152"
    @State private var tab = Tab.summary
    @State private var showZones = false

    enum Tab: String, CaseIterable { case summary = "Summary", text = "NWS text", history = "Past 3 days" }

    private var zone: MarineZone { MarineZone.all.first { $0.code == zoneCode } ?? MarineZone.all[0] }
    private var forecast: ZoneForecast? { store.marineText.flatMap { CWFParser.zone(zone, in: $0) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Button { showZones = true } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("REGION · \(zone.code) · NWS GRAY ME").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text(zone.name).font(.headline)
                        }
                        Spacer()
                        Text("Change").font(.subheadline.weight(.semibold))
                    }
                    .padding(12)
                    .background(.background, in: .rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)

                Picker("View", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                switch tab {
                case .summary: summary
                case .text: rawText
                case .history: history
                }
            }
            .padding(12)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Marine forecast")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showZones) { zonePicker.presentationDetents([.medium]) }
    }

    // MARK: Summary

    @ViewBuilder private var summary: some View {
        if let forecast {
            ForEach(forecast.advisories, id: \.self) { a in
                Label(a, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color.orange.opacity(0.15), in: .rect(cornerRadius: 12))
                    .foregroundStyle(Color(red: 0.48, green: 0.29, blue: 0.02))
            }
            ForEach(forecast.periods) { p in PeriodCard(period: p) }
            if let issued = store.marineIssued {
                Text("Issued \(issued.formatted(date: .abbreviated, time: .shortened))").font(.footnote).foregroundStyle(.secondary)
            }
        } else {
            unavailable
        }
    }

    // MARK: NWS text

    @ViewBuilder private var rawText: some View {
        if let forecast {
            if let issued = store.marineIssued {
                Text("Issued \(issued.formatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(forecast.raw)
                .font(.system(.footnote, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.background, in: .rect(cornerRadius: 12))
            if let text = store.marineText, let synopsis = CWFParser.synopsis(text) {
                DisclosureGroup("Synopsis") {
                    Text(synopsis).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)
                .background(.background, in: .rect(cornerRadius: 12))
            }
        } else {
            unavailable
        }
    }

    // MARK: Past 3 days

    @ViewBuilder private var history: some View {
        Text("What NWS forecast that morning vs. the highest wind and waves measured at buoy \(NDBC.station) (Portland).")
            .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        let cal = Calendar.current
        ForEach(1...3, id: \.self) { back in
            let day = cal.date(byAdding: .day, value: -back, to: cal.startOfDay(for: Date()))!
            let issue = store.marineHistory.filter { cal.isDate($0.issued, inSameDayAs: day) }.min { $0.issued < $1.issued }
            let period = issue.flatMap { CWFParser.zone(zone, in: $0.text)?.periods.first }
            let measured = store.buoyDays.first { cal.isDate($0.day, inSameDayAs: day) }
            HistoryCard(day: day, forecast: period, measured: measured)
        }
    }

    private var unavailable: some View {
        Text(store.isSyncing ? "Downloading the marine forecast…" : "No marine forecast saved yet. Connect to download it.")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 120)
    }

    private var zonePicker: some View {
        NavigationStack {
            List(MarineZone.all) { z in
                Button {
                    zoneCode = z.code
                    showZones = false
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(z.name).font(.headline)
                            Text(z.code).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if z.code == zoneCode { Image(systemName: "checkmark").foregroundStyle(.tint) }
                    }
                }
                .buttonStyle(.plain)
            }
            .navigationTitle("Forecast region")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showZones = false } }
        }
    }
}

private struct PeriodCard: View {
    let period: MarinePeriod

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(period.name.capitalized).font(.title3.bold())
            FlowChips(chips: period.chips)
            Text(period.text).font(.subheadline).foregroundStyle(.secondary)
            Text("Kayak read: " + period.kayakRead)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(period.isRough ? Color(red: 0.48, green: 0.29, blue: 0.02) : Color(red: 0.12, green: 0.35, blue: 0.31))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background, in: .rect(cornerRadius: 14))
    }
}

/// Wrapping row of small chips.
private struct FlowChips: View {
    let chips: [String]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chipViews }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) { ForEach(Array(chips.prefix(2)), id: \.self) { chip($0) } }
                HStack(spacing: 6) { ForEach(Array(chips.dropFirst(2)), id: \.self) { chip($0) } }
            }
        }
    }

    private var chipViews: some View { ForEach(chips, id: \.self) { chip($0) } }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(Color.teal.opacity(0.12), in: .rect(cornerRadius: 8))
            .lineLimit(1)
    }
}

private struct HistoryCard: View {
    let day: Date
    let forecast: MarinePeriod?
    let measured: BuoyDay?

    private var verdict: (text: String, color: Color)? {
        guard let range = forecast?.windRange, let wind = measured?.windKnots else { return nil }
        let w = Int(wind.rounded())
        if w > range.upperBound + 3 { return ("Under-forecast", .red) }
        if w < range.lowerBound - 3 { return ("Over-forecast", .orange) }
        return ("Spot on", .green)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).font(.title3.bold())
                Spacer()
                if let verdict {
                    Text(verdict.text).font(.caption.weight(.bold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(verdict.color.opacity(0.15), in: .capsule)
                        .foregroundStyle(verdict.color)
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    Text("")
                    Text("Forecast").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text("Measured").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                GridRow {
                    Text("Wind").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(forecast.flatMap { p in p.windRange.map { "\(p.windDirection ?? "") \($0.lowerBound)–\($0.upperBound) kt" } } ?? "—")
                    Text(measured?.windKnots.map { w in
                        String(format: "%.0f kt", w) + (measured?.gustKnots.map { String(format: ", gust %.0f", $0) } ?? "")
                    } ?? "—").bold()
                }
                GridRow {
                    Text("Seas").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(forecast?.seasRange.map { "\($0.lowerBound)–\($0.upperBound) ft" } ?? "—")
                    Text(measured?.wavesFeet.map { String(format: "%.1f ft", $0) } ?? "—").bold()
                }
            }
            .font(.subheadline)
            if forecast == nil {
                Text("No forecast saved for this day.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background, in: .rect(cornerRadius: 14))
    }
}
