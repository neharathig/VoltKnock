import Foundation
import IOKit.ps

struct BatteryState: Equatable {
    var hasBattery: Bool
    var percent: Int
    /// True whenever a charger is connected (even if the battery is full).
    var onAC: Bool
    /// Minutes until empty, if macOS has an estimate.
    var minutesRemaining: Int?

    /// "About 40 minutes left." or "" when unknown.
    var remainingText: String {
        guard let m = minutesRemaining, m > 0 else { return "" }
        if m < 60 { return "About \(m) minutes left." }
        let h = m / 60, r = m % 60
        return r == 0 ? "About \(h) h left." : "About \(h) h \(r) min left."
    }
}

enum Battery {
    /// Reads the internal battery. Returns a `hasBattery == false` state on desktops.
    static func read() -> BatteryState {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return BatteryState(hasBattery: false, percent: 100, onAC: true, minutesRemaining: nil) }

        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType
            else { continue }
            let current = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let maxCap = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let percent = maxCap > 0 ? Int((Double(current) / Double(maxCap) * 100).rounded()) : current
            let onAC = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let tte = d[kIOPSTimeToEmptyKey] as? Int
            return BatteryState(hasBattery: true, percent: percent, onAC: onAC,
                                minutesRemaining: (tte ?? -1) > 0 ? tte : nil)
        }
        return BatteryState(hasBattery: false, percent: 100, onAC: true, minutesRemaining: nil)
    }
}

/// Calls `onChange` immediately when power state changes, and on a timer as a safety net.
final class BatteryMonitor {
    var onChange: ((BatteryState) -> Void)?
    /// Debug override from `--fake-percent`.
    var fake: BatteryState?

    private var timer: Timer?
    private var source: CFRunLoopSource?

    func start(pollSeconds: Double) {
        stop()
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<BatteryMonitor>.fromOpaque(ctx).takeUnretainedValue().poll()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
            source = src
        }
        let t = Timer(timeInterval: pollSeconds, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        poll()
    }

    func stop() {
        timer?.invalidate(); timer = nil
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes); source = nil }
    }

    func poll() { onChange?(current()) }

    func current() -> BatteryState { fake ?? Battery.read() }

    deinit { stop() }
}
