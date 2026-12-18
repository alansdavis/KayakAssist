import Foundation

/// Map overlays the user can switch on and off independently.
enum Overlay: String, CaseIterable, Identifiable {
    case wind, current, tide, route, course
    var id: String { rawValue }

    var title: String {
        switch self {
        case .wind: "Wind"
        case .current: "Current"
        case .tide: "Tide"
        case .route: "Route"
        case .course: "Course"
        }
    }
}
