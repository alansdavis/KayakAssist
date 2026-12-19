import SwiftUI

/// The one-word sky for an hour, which sets the icon, the card colour and the kayak read.
enum WeatherKind {
    case storm, rain, fog, cloud, sun, moon

    init(_ s: WeatherSummary, at date: Date) {
        let hour = Calendar.current.component(.hour, from: date)
        if (s.thunderChance ?? 0) >= 10 { self = .storm }
        else if (s.rainChance ?? 0) >= 40 { self = .rain }
        else if s.hasFog { self = .fog }
        else if (s.rainChance ?? 0) >= 20 { self = .cloud }
        else { self = (7...16).contains(hour) ? .sun : .moon }
    }

    var symbol: String {
        switch self {
        case .storm: "cloud.bolt.rain.fill"
        case .rain: "cloud.rain.fill"
        case .fog: "cloud.fog.fill"
        case .cloud: "cloud.fill"
        case .sun: "sun.max.fill"
        case .moon: "moon.stars.fill"
        }
    }

    var symbolColor: Color {
        switch self {
        case .storm: .purple
        case .rain: .blue
        case .fog, .cloud: .gray
        case .sun: .orange
        case .moon: .indigo
        }
    }

    var sky: String {
        switch self {
        case .storm: "Thunderstorms possible"
        case .rain: "Rain likely"
        case .fog: "Fog"
        case .cloud: "Clouds, a few showers"
        case .sun: "Sunny"
        case .moon: "Clear"
        }
    }

    var gradient: LinearGradient {
        let colors: [Color] = switch self {
        case .storm: [Color(red: 0.30, green: 0.11, blue: 0.58), Color(red: 0.49, green: 0.13, blue: 0.81)]
        case .rain: [Color(red: 0.12, green: 0.23, blue: 0.54), Color(red: 0.15, green: 0.39, blue: 0.92)]
        case .fog: [Color(red: 0.20, green: 0.25, blue: 0.33), Color(red: 0.39, green: 0.45, blue: 0.55)]
        case .cloud: [Color(red: 0.20, green: 0.25, blue: 0.33), Color(red: 0.05, green: 0.45, blue: 0.56)]
        case .sun: [Color(red: 0.05, green: 0.45, blue: 0.56), Color(red: 0.05, green: 0.65, blue: 0.91)]
        case .moon: [Color(red: 0.06, green: 0.09, blue: 0.16), Color(red: 0.12, green: 0.23, blue: 0.37)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension WeatherSummary {
    /// One line on what the weather means for paddling.
    var kayakRead: String {
        if (thunderChance ?? 0) >= 10 { return "Thunder risk: get off open water and stay near a landing." }
        if hasFog { return "Fog: under 1 nm. Hold a compass course and stay near shore." }
        if (windKnots ?? 0) >= 15 || (gustKnots ?? 0) >= 20 {
            return "Breezy: expect chop in open water and wind against tide."
        }
        return "Good paddling conditions."
    }

    var isGoodToGo: Bool { kayakRead == "Good paddling conditions." }

    var windFromName: String { Self.compassName(windFrom) }

    static func compassName(_ degrees: Double?) -> String {
        guard let degrees else { return "—" }
        let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        return names[Int((degrees + 22.5) / 45) % 8]
    }

    var visibilityText: String {
        guard let v = visibilityNM else { return "—" }
        if v < 1 { return v < 0.5 ? "¼ nm" : "½ nm" }
        return v >= 10 ? "10+ nm" : String(format: "%.0f nm", v)
    }
}
