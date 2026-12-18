import Foundation
import Observation

/// The time the user is looking at. Every overlay reads from this, so stepping
/// the timeline moves wind, current and tide forward and, for times already
/// passed today, shows where you were on your track.
@Observable
final class TimeCursor {
    private(set) var selected: Date
    let range: ClosedRange<Date>

    /// From the start of today (to review today's track) to `hoursAhead` ahead.
    init(now: Date = .now, hoursAhead: Int = 72) {
        let hour = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        let dayStart = Calendar.current.startOfDay(for: now)
        selected = now
        range = dayStart...hour.addingTimeInterval(TimeInterval(hoursAhead * 3600))
    }

    func step(minutes: Int) {
        let next = selected.addingTimeInterval(TimeInterval(minutes * 60))
        selected = min(max(next, range.lowerBound), range.upperBound)
    }

    func step(hours: Int) { step(minutes: hours * 60) }

    /// Sets the time directly (from the slider), kept within range.
    func set(_ date: Date) { selected = min(max(date, range.lowerBound), range.upperBound) }

    /// Today, midnight to midnight: the slider's range.
    var today: ClosedRange<Date> {
        let start = range.lowerBound
        return start...start.addingTimeInterval(24 * 3600)
    }

    func jumpToNow() {
        let now = Date()
        selected = min(max(now, range.lowerBound), range.upperBound)
    }
}
