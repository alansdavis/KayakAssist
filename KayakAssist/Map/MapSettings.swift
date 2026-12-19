import SwiftUI
import Foundation
import Observation

/// What the map home shows. Changed from the long-press tool grid.
@Observable
final class MapSettings {
    var showTimeline = false
    var showZoomButtons = true
    var overlays: Set<Overlay> = []  // all off at start; turn on from the long-press tools

    /// The coloured forecast layer (wind, gusts, waves, rain…). Remembered.
    var fieldLayer: FieldLayer = FieldLayer(rawValue: UserDefaults.standard.string(forKey: "fieldLayer") ?? "") ?? .wind {
        didSet { UserDefaults.standard.set(fieldLayer.rawValue, forKey: "fieldLayer") }
    }

    /// How strongly the forecast layer is drawn over the chart (0.2–1). Remembered.
    var fieldOpacity: Double = UserDefaults.standard.object(forKey: "fieldOpacity") as? Double ?? 0.45 {
        didSet { UserDefaults.standard.set(fieldOpacity, forKey: "fieldOpacity") }
    }

    /// Moving streaks for wind and waves. Always still while recording a track, to save battery.
    var animateFlow: Bool = UserDefaults.standard.object(forKey: "animateFlow") as? Bool ?? true {
        didSet { UserDefaults.standard.set(animateFlow, forKey: "animateFlow") }
    }

    /// Colour of the wind and wave streaks; white is hard to see over light colours. Remembered.
    var streakColor: StreakColor = StreakColor(rawValue: UserDefaults.standard.string(forKey: "streakColor") ?? "") ?? .white {
        didSet { UserDefaults.standard.set(streakColor.rawValue, forKey: "streakColor") }
    }

    /// Remembered between launches.
    /// Base map: NOAA chart, USGS topo or topo + aerial. Remembered.
    var mapStyle: MapStyle = MapStyle.saved {
        didSet { MapStyle.saved = mapStyle }
    }

    var detail: ChartDetail = ChartDetail(rawValue: UserDefaults.standard.integer(forKey: "chartDetail")) ?? .standard {
        didSet { UserDefaults.standard.set(detail.rawValue, forKey: "chartDetail") }
    }

    func toggle(_ overlay: Overlay) {
        if overlays.contains(overlay) { overlays.remove(overlay) } else { overlays.insert(overlay) }
    }
}

/// Colours offered for the wind and wave streaks.
enum StreakColor: String, CaseIterable, Identifiable {
    case white, black, charcoal, yellow, navy
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var color: Color {
        switch self {
        case .white: .white
        case .black: .black
        case .charcoal: Color(red: 0.25, green: 0.25, blue: 0.28)
        case .yellow: Color(red: 1, green: 0.9, blue: 0.2)
        case .navy: Color(red: 0.05, green: 0.12, blue: 0.4)
        }
    }
}
