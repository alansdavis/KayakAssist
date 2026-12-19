import CoreLocation
import SwiftUI

/// SOS: your position in large type and the radio call to read out, with Call 911 and
/// Text position. Position comes from GPS, which works with no signal.
struct EmergencyView: View {
    @Environment(LocationService.self) private var location
    @Environment(\.dismiss) private var dismiss
    @AppStorage("sosCaller") private var caller = ""
    @State private var editingCaller = false
    @State private var callerDraft = ""

    private var callerName: String { caller.isEmpty ? "[your kayak or name]" : caller }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Emergency").font(.system(size: 28, weight: .bold))
                Spacer()
                Button("Close") { dismiss() }.font(.headline).frame(minHeight: 44)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Color(red: 0.61, green: 0.11, blue: 0.11))

            TimelineView(.periodic(from: .now, by: 5)) { context in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        positionCard(now: context.date)
                        radioCall
                        HStack {
                            Text(caller.isEmpty ? "Set the name rescuers will hear." : "Caller: \(caller)")
                                .font(.footnote).foregroundStyle(.secondary)
                            Spacer()
                            Button(caller.isEmpty ? "Set name" : "Change") {
                                callerDraft = caller.isEmpty ? "sea kayak " : caller
                                editingCaller = true
                            }
                            .font(.footnote.weight(.semibold))
                        }
                    }
                    .padding(12)
                }
            }

            actions
        }
        .background(Color(.systemGroupedBackground))
        .onAppear { location.start() }
        .alert("Who is calling?", isPresented: $editingCaller) {
            TextField("sea kayak Red Heron", text: $callerDraft)
            Button("Save") { caller = callerDraft.trimmingCharacters(in: .whitespaces) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your boat or your name, as you'd say it on the radio.")
        }
    }

    // MARK: Position

    private func positionCard(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("YOUR POSITION").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Spacer()
                if let fix = location.location {
                    Text(String(format: "GPS ±%.0f m · %@ ago", fix.horizontalAccuracy,
                                Duration.seconds(max(0, now.timeIntervalSince(fix.timestamp))).formatted(.units(allowed: [.minutes, .seconds], width: .narrow))))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(fix.horizontalAccuracy <= 25 ? Color.green : Color.orange)
                }
            }
            if let c = location.location?.coordinate {
                Text(Self.ddm(c.latitude, isLat: true) + "\n" + Self.ddm(c.longitude, isLat: false))
                    .font(.system(size: 30, weight: .bold, design: .monospaced))
                    .minimumScaleFactor(0.7)
                    .textSelection(.enabled)
                Text(String(format: "%.5f, %.5f", c.latitude, c.longitude) + (landmark(c).map { " · " + $0 } ?? ""))
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                Text("Finding your position…").font(.title2.bold())
                Text("Make sure Location is allowed for KayakAssist in Settings.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(red: 0.61, green: 0.11, blue: 0.11), lineWidth: 2))
    }

    // MARK: Radio call

    private var radioCall: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SAY THIS · VHF CHANNEL 16").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
            Text(callText)
                .font(.system(size: 22, weight: .medium))
                .lineSpacing(4)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background, in: .rect(cornerRadius: 14))
    }

    private var callText: AttributedString {
        var s = AttributedString()
        func add(_ text: String, bold: Bool = false) {
            var part = AttributedString(text)
            if bold { part.font = .system(size: 22, weight: .bold) }
            s += part
        }
        add("MAYDAY, MAYDAY, MAYDAY.\n", bold: true)
        add("This is ")
        add(callerName, bold: true)
        add(", \(callerName), \(callerName).\nMAYDAY \(callerName).\nMy position is ")
        if let c = location.location?.coordinate {
            add(Self.spoken(c.latitude, isLat: true) + ", " + Self.spoken(c.longitude, isLat: false), bold: true)
            if let mark = landmark(c) { add(",\n"); add(mark, bold: true) }
        } else {
            add("[read from GPS]", bold: true)
        }
        add(".\nOver.")
        return s
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Link(destination: URL(string: "tel://911")!) {
                    Text("Call 911").font(.title3.weight(.heavy)).frame(maxWidth: .infinity, minHeight: 56)
                }
                .background(Color(red: 0.61, green: 0.11, blue: 0.11), in: .rect(cornerRadius: 14))
                Link(destination: smsURL) {
                    Text("Text position").font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                }
                .background(Color(red: 0.05, green: 0.16, blue: 0.23), in: .rect(cornerRadius: 14))
            }
            .foregroundStyle(.white)
            Text("No signal? On iPhone 14 or later, if a 911 call can't connect, your iPhone may offer Emergency SOS via satellite.")
                .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 16)
        .background(.bar)
    }

    private var smsURL: URL {
        var body = "MAYDAY. \(callerName) needs help."
        if let c = location.location?.coordinate {
            body += " Position \(Self.ddm(c.latitude, isLat: true)) \(Self.ddm(c.longitude, isLat: false))"
            if let mark = landmark(c) { body += ", \(mark)" }
            body += String(format: ". Map: https://maps.apple.com/?ll=%.5f,%.5f", c.latitude, c.longitude)
        }
        let encoded = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "sms:&body=\(encoded)") ?? URL(string: "sms:")!
    }

    // MARK: Formatting

    /// 43° 58.214′ N
    static func ddm(_ value: Double, isLat: Bool) -> String {
        let deg = Int(abs(value)), min = (abs(value) - Double(deg)) * 60
        let hemi = isLat ? (value >= 0 ? "N" : "S") : (value >= 0 ? "E" : "W")
        return isLat ? String(format: "%02d° %06.3f′ %@", deg, min, hemi) : String(format: "%03d° %06.3f′ %@", deg, min, hemi)
    }

    /// "43 degrees 58.2 minutes north"
    static func spoken(_ value: Double, isLat: Bool) -> String {
        let deg = Int(abs(value)), min = (abs(value) - Double(deg)) * 60
        let hemi = isLat ? (value >= 0 ? "north" : "south") : (value >= 0 ? "east" : "west")
        return String(format: isLat ? "%d degrees %.1f minutes %@" : "%03d degrees %.1f minutes %@", deg, min, hemi)
    }

    /// "0.6 miles southeast of Hog Island", from a built-in list of midcoast places.
    private func landmark(_ c: CLLocationCoordinate2D) -> String? {
        let here = LatLon(c)
        guard let place = NamedPlace.all.min(by: { Nav.nm($0.position, here) < Nav.nm($1.position, here) }) else { return nil }
        let nm = Nav.nm(place.position, here)
        guard nm <= 10 else { return nil }
        if nm < 0.1 { return "at \(place.name)" }
        let dir = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"]
        let bearing = Nav.bearing(place.position, here)
        return String(format: "%.1f miles %@ of %@", nm, dir[Int((bearing + 22.5) / 45) % 8], place.name)
    }
}

/// Named places used to describe where you are.
struct NamedPlace {
    let name: String
    let position: LatLon

    static let all: [NamedPlace] = [
        .init(name: "Hog Island", position: .init(lat: 43.9673, lon: -69.4256)),
        .init(name: "the Crotch Islands", position: .init(lat: 43.9692, lon: -69.4112)),
        .init(name: "Hog Island Bar", position: .init(lat: 43.9565, lon: -69.4281)),
    ] + TideStore.tideStations.map { NamedPlace(name: $0.name, position: $0.position) }
}
