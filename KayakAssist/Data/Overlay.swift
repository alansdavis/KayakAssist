import Foundation

/// Map overlays the user can switch on and off independently.
enum Overlay: String, CaseIterable, Identifiable {
    case wind, current, tide, weather, route, track, predicted, course
    var id: String { rawValue }

    var title: String {
        switch self {
        case .wind: "Wind"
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
        case .wind: "wind"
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
