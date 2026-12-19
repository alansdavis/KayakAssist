import Foundation

/// Map overlays the user can switch on and off independently.
enum Overlay: String, CaseIterable, Identifiable {
    case forecastMap, current, tide, weather, route, track, predicted, course
    var id: String { rawValue }

    var title: String {
        switch self {
        case .forecastMap: "Forecast map"
        case .current: "Current"
        case .tide: "Tide"
        case .weather: "Weather"
        case .route: "Route"
        case .track: "Track"
        case .predicted: "Predicted"
        case .course: "Course"
        }
    }

    var symbol: String {
        switch self {
        case .forecastMap: "square.3.layers.3d.top.filled"
        case .current: "arrow.left.arrow.right"
        case .tide: "water.waves"
        case .weather: "cloud.sun"
        case .route: "point.topleft.down.to.point.bottomright.curvepath"
        case .track: "point.bottomleft.forward.to.point.topright.scurvepath"
        case .predicted: "clock.arrow.circlepath"
        case .course: "location.north.line"
        }
    }
}
