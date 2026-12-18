import AppKit

/// Wires the battery monitor, the planner, the alert windows and the menu bar together.
final class AppController: NSObject {
    private(set) var config: Config
    private var planner: Planner
    private let presenter: AlertPresenter
    private let monitor = BatteryMonitor()
    private var status: StatusController!

    private(set) var lastState = Battery.read()
    private(set) var muteUntil: Date?

    init(fake: BatteryState?) {
        let loaded = ConfigStore.load()
        config = loaded.config
        planner = Planner(levels: loaded.config.levels)
        presenter = AlertPresenter(config: loaded.config)
        super.init()
        monitor.fake = fake
        if let problem = loaded.problem { FileHandle.standardError.write(Data("VoltKnock: \(problem)\n".utf8)) }

        presenter.onSnooze = { [weak self] level, seconds in
            self?.planner.snooze(level: level.percent, until: Date().addingTimeInterval(seconds))
        }
        monitor.onChange = { [weak self] state in self?.handle(state) }
        status = StatusController(app: self)
    }

    func start() {
        monitor.start(pollSeconds: config.pollSeconds)
    }

    // MARK: Battery updates

    private func handle(_ state: BatteryState) {
        lastState = state
        defer { status.refresh() }
        guard state.hasBattery else { return }

        switch planner.evaluate(percent: state.percent, onAC: state.onAC, now: Date(), muted: isMuted) {
        case .clear:
            presenter.dismissAll()
        case .fire(let level):
            presenter.dismiss(except: level.percent)
            presenter.present(level: level, state: state)
        case .hold(let level):
            presenter.dismiss(except: level.percent)
        }
    }

    // MARK: Menu actions

    var isMuted: Bool { muteUntil.map { Date() < $0 } ?? false }

    func mute(minutes: Int) {
        muteUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
        presenter.dismissAll()
        status.refresh()
    }

    func unmute() {
        muteUntil = nil
        monitor.poll()
    }

    func preview(_ level: AlertLevel) {
        var s = lastState
        s.percent = level.percent
        s.onAC = false
        if s.minutesRemaining == nil { s.minutesRemaining = level.percent * 2 }
        presenter.present(level: level, state: s, isPreview: true)
    }

    /// Shows the level closest to `percent`. Used by the `--preview` launch flag.
    func preview(percent: Int) {
        guard let level = config.levels.min(by: { abs($0.percent - percent) < abs($1.percent - percent) }) else { return }
        preview(level)
    }

    func reloadConfig() {
        let loaded = ConfigStore.load()
        config = loaded.config
        planner = Planner(levels: loaded.config.levels)
        presenter.config = loaded.config
        monitor.start(pollSeconds: loaded.config.pollSeconds)
        status.refresh()
        if let problem = loaded.problem {
            let alert = NSAlert()
            alert.messageText = "VoltKnock config problem"
            alert.informativeText = problem
            alert.runModal()
        }
    }

    func nextLevel() -> AlertLevel? {
        planner.nextLevel(below: lastState.percent)
    }

    func quit() {
        presenter.dismissAll()
        NSApp.terminate(nil)
    }
}
