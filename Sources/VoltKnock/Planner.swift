import Foundation

/// Pure decision logic: given the battery, decide whether to show an alert now.
/// No UI and no clocks in here, so it is easy to test.
struct Planner {
    enum Decision: Equatable {
        /// Nothing to show; close any alert that is open.
        case clear
        /// Show (or repeat) this level's alert.
        case fire(AlertLevel)
        /// This level is current but it is not time to alert again.
        case hold(AlertLevel)
    }

    private(set) var levels: [AlertLevel]
    private var nextFire: [Int: Date] = [:]

    init(levels: [AlertLevel]) {
        self.levels = levels.sorted { $0.percent > $1.percent }
    }

    mutating func evaluate(percent: Int, onAC: Bool, now: Date, muted: Bool) -> Decision {
        if onAC {
            nextFire.removeAll()
            return .clear
        }
        // The battery went back above a level: arm it again.
        nextFire = nextFire.filter { percent <= $0.key }

        // The most severe level we are at or below.
        guard let level = levels.filter({ percent <= $0.percent }).min(by: { $0.percent < $1.percent }) else {
            return .clear
        }
        if muted { return .hold(level) }

        let due = nextFire[level.percent].map { now >= $0 } ?? true
        guard due else { return .hold(level) }

        if let every = level.repeatSeconds, every > 0 {
            nextFire[level.percent] = now.addingTimeInterval(TimeInterval(every))
        } else {
            nextFire[level.percent] = .distantFuture
        }
        return .fire(level)
    }

    /// Delay the next alert of `percent` until `date`.
    mutating func snooze(level percent: Int, until date: Date) {
        nextFire[percent] = date
    }

    /// The next level that will fire as the battery drains, if any.
    func nextLevel(below percent: Int) -> AlertLevel? {
        levels.filter { $0.percent < percent }.max(by: { $0.percent < $1.percent })
    }
}
