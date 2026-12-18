import Foundation

/// How much chart detail to show at a given zoom.
///
/// NOAA draws each zoom level with its own set of names, soundings and symbols.
/// Changing the tile size picks which of NOAA's levels fills the screen:
/// - Simpler: the next level out, drawn twice as large (bigger text, more names, fewer soundings).
/// - Standard: the level that matches your zoom.
/// - More detail: the next level in, drawn at half size (more soundings and symbols, smaller text).
enum ChartDetail: Int, CaseIterable, Identifiable {
    case simpler = -1
    case standard = 0
    case more = 1

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .simpler: "Simpler"
        case .standard: "Standard"
        case .more: "More detail"
        }
    }

    var tileSize: Int {
        switch self {
        case .simpler: 512
        case .standard: 256
        case .more: 128
        }
    }
}
