import Foundation

/// Map overlays the user can switch on and off independently.
enum Overlay: String, CaseIterable, Identifiable {
    case wind, current, tide, rain, fog, route, course
    var id: String { rawValue }

    var title: String {
        switch self {
        case .wind: "Wind"
        case .current: "Current"
        case .tide: "Tide"
        case .rain: "Rain"
        case .fog: "Fog"
        case .route: "Route"
        case .course: "Course"
        }
    }

    var symbol: String {
        switch self {
        case .wind: "wind"
        case .current: "arrow.left.arrow.right"
        case .tide: "water.waves"
        case .rain: "cloud.rain"
        case .fog: "cloud.fog"
        case .route: "point.topleft.down.to.point.bottomright.curvepath"
        case .course: "location.north.line"
        }
    }
}
