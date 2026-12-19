import AppKit
import ServiceManagement

/// Wires the battery monitor, the planners, the alert windows and the menu bar together.
final class AppController: NSObject {
    private(set) var config: Config
    private var planners: [Direction: Planner]
    private let presenter: AlertPresenter
    private let monitor = BatteryMonitor()
    private var status: StatusController!

    private(set) var lastState = Battery.read()
    private(set) var muteUntil: Date?

    init(fake: BatteryState?) {
        let loaded = ConfigStore.load()
        config = loaded.config
        planners = AppController.makePlanners(loaded.config)
        presenter = AlertPresenter(config: loaded.config)
        super.init()
        monitor.fake = fake
        if let problem = loaded.problem { FileHandle.standardError.write(Data("VoltKnock: \(problem)\n".utf8)) }

        presenter.onSnooze = { [weak self] level, direction, seconds in
            self?.planners[direction]?.snooze(level: level.percent, until: Date().addingTimeInterval(seconds))
        }
        monitor.onChange = { [weak self] state in self?.handle(state) }
        status = StatusController(app: self)
    }

    private static func makePlanners(_ config: Config) -> [Direction: Planner] {
        [.draining: Planner(levels: config.levels, direction: .draining),
         .filling: Planner(levels: config.unplugLevels, direction: .filling)]
    }

    func start() {
        enableLaunchAtLoginOnce()
        monitor.start(pollSeconds: config.pollSeconds)
    }

    /// First launch: register as a login item so the menu bar icon is always there after restart.
    /// Later changes through the menu are respected.
    private func enableLaunchAtLoginOnce() {
        let key = "didAutoEnableLogin"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        if SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
    }

    // MARK: Battery updates

    private func handle(_ state: BatteryState) {
        lastState = state
        defer { status.refresh() }
        guard state.hasBattery else { return }

        for direction in [Direction.draining, .filling] {
            guard let decision = planners[direction]?.evaluate(
                percent: state.percent, onAC: state.onAC, now: Date(), muted: isMuted) else { continue }
            switch decision {
            case .clear:
                presenter.dismissAll(direction: direction)
            case .fire(let level):
                presenter.dismiss(direction: direction, except: level.percent)
                presenter.present(level: level, direction: direction, state: state)
            case .hold(let level):
                presenter.dismiss(direction: direction, except: level.percent)
            }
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

    func preview(_ level: AlertLevel, direction: Direction) {
        var s = lastState
        s.percent = level.percent
        s.onAC = direction == .filling
        if direction == .draining, s.minutesRemaining == nil { s.minutesRemaining = level.percent * 2 }
        presenter.present(level: level, direction: direction, state: s, isPreview: true)
    }

    /// Shows the level closest to `percent`. Used by the `--preview` launch flag.
    func preview(percent: Int) {
        let all = config.levels.map { ($0, Direction.draining) } + config.unplugLevels.map { ($0, Direction.filling) }
        guard let best = all.min(by: { abs($0.0.percent - percent) < abs($1.0.percent - percent) }) else { return }
        preview(best.0, direction: best.1)
    }

    /// Changes a setting from the menu, saves it to the config file and applies it.
    func updateConfig(_ change: (inout Config) -> Void) {
        var c = config
        change(&c)
        ConfigStore.save(c)
        reloadConfig()
    }

    func reloadConfig() {
        let loaded = ConfigStore.load()
        config = loaded.config
        planners = AppController.makePlanners(loaded.config)
        presenter.config = loaded.config
        if !stopped { monitor.start(pollSeconds: loaded.config.pollSeconds) }
        status.refresh()
        if let problem = loaded.problem {
            let alert = NSAlert()
            alert.messageText = "VoltKnock config problem"
            alert.informativeText = problem
            alert.runModal()
        }
    }

    /// The next alert that will fire, given the current battery and whether it is charging.
    func nextLevel() -> AlertLevel? {
        let direction: Direction = lastState.onAC ? .filling : .draining
        return planners[direction]?.nextLevel(from: lastState.percent)
    }

    /// Most severe enabled level currently reached, if any.
    func reachedLevel() -> (AlertLevel, Direction)? {
        let s = lastState
        let direction: Direction = s.onAC ? .filling : .draining
        guard let planner = planners[direction],
              let level = planner.levels.last(where: { direction == .draining ? s.percent <= $0.percent : s.percent >= $0.percent })
        else { return nil }
        return (level, direction)
    }

    /// Monitoring switched off from the menu. The menu bar icon stays so it can be started again.
    private(set) var stopped = false

    func stopMonitoring() {
        stopped = true
        monitor.stop()
        presenter.dismissAll()
        status.refresh()
    }

    func startMonitoring() {
        stopped = false
        monitor.start(pollSeconds: config.pollSeconds)
        status.refresh()
    }

    func quit() {
        presenter.dismissAll()
        NSApp.terminate(nil)
    }
}
