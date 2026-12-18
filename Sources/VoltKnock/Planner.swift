import Foundation

/// Pure decision logic: given the battery, decide whether to show an alert now.
/// No UI and no clocks in here, so it is easy to test.
///
/// One planner handles one `Direction`:
/// - `.draining`: on battery, alerts fire as the charge falls to each level.
/// - `.filling`: on the charger, alerts fire as the charge rises to each level.
struct Planner {
    enum Decision: Equatable {
        /// Nothing to show; close any alert of this direction that is open.
        case clear
        /// Show (or repeat) this level's alert.
        case fire(AlertLevel)
        /// This level is current but it is not time to alert again.
        case hold(AlertLevel)
    }

    let direction: Direction
    /// Enabled levels only, ordered from least to most severe.
    private(set) var levels: [AlertLevel]
    private var nextFire: [Int: Date] = [:]

    init(levels: [AlertLevel], direction: Direction) {
        self.direction = direction
        let enabled = levels.filter { $0.enabled ?? true }
        self.levels = enabled.sorted {
            direction == .draining ? $0.percent > $1.percent : $0.percent < $1.percent
        }
    }

    private func reached(_ levelPercent: Int, by percent: Int) -> Bool {
        direction == .draining ? percent <= levelPercent : percent >= levelPercent
    }

    mutating func evaluate(percent: Int, onAC: Bool, now: Date, muted: Bool) -> Decision {
        let active = direction == .draining ? !onAC : onAC
        if !active {
            nextFire.removeAll()
            return .clear
        }
        // The battery moved back past a level: arm it again.
        nextFire = nextFire.filter { reached($0.key, by: percent) }

        // The most severe level that has been reached (levels are ordered, last is most severe).
        guard let level = levels.last(where: { reached($0.percent, by: percent) }) else {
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

    /// The next level that will fire as the battery moves in this direction, if any.
    func nextLevel(from percent: Int) -> AlertLevel? {
        levels.first { !reached($0.percent, by: percent) }
    }
}
