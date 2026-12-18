import Foundation
import Observation

/// The forecast hour the user is looking at. Every overlay reads from this,
/// so stepping the scrubber updates wind, current and tide together.
@Observable
final class TimeCursor {
    private(set) var selected: Date
    let range: ClosedRange<Date>

    init(now: Date = .now, hoursAhead: Int = 72) {
        let start = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        selected = start
        range = start...start.addingTimeInterval(TimeInterval(hoursAhead * 3600))
    }

    func step(hours: Int) {
        let next = selected.addingTimeInterval(TimeInterval(hours * 3600))
        selected = min(max(next, range.lowerBound), range.upperBound)
    }

    func jumpToNow() { selected = range.lowerBound }
}
