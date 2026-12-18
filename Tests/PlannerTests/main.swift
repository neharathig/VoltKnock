import Foundation
var fails = 0
func check(_ c: Bool, _ m: String) { if !c { fails += 1; print("FAIL:", m) } }
func name(_ d: Planner.Decision) -> String { switch d { case .clear: return "clear"; case .fire(let l): return "fire\(l.percent)"; case .hold(let l): return "hold\(l.percent)" } }
let d = Config.defaults
let t0 = Date()
var hi = Planner(levels: d.unplugLevels, direction: .filling)
check(name(hi.evaluate(percent: 85, onAC: true, now: t0, muted: false)) == "clear", "80 disabled so 85 clear")
check(name(hi.evaluate(percent: 91, onAC: true, now: t0, muted: false)) == "fire90", "91 fires 90")
check(name(hi.evaluate(percent: 92, onAC: true, now: t0.addingTimeInterval(5), muted: false)) == "hold90", "92 holds")
check(name(hi.evaluate(percent: 96, onAC: true, now: t0.addingTimeInterval(10), muted: false)) == "fire95", "96 fires 95")
check(name(hi.evaluate(percent: 96, onAC: true, now: t0.addingTimeInterval(200), muted: false)) == "hold95", "95 holds before 300s")
check(name(hi.evaluate(percent: 96, onAC: true, now: t0.addingTimeInterval(311), muted: false)) == "fire95", "95 repeats after 300s")
check(name(hi.evaluate(percent: 100, onAC: true, now: t0.addingTimeInterval(320), muted: false)) == "fire100", "100 fires")
check(name(hi.evaluate(percent: 100, onAC: false, now: t0.addingTimeInterval(330), muted: false)) == "clear", "unplug clears")
check(name(hi.evaluate(percent: 91, onAC: true, now: t0.addingTimeInterval(400), muted: false)) == "fire90", "re-armed after unplug")
check(hi.nextLevel(from: 91)?.percent == 95, "next after 91 is 95")
check(hi.nextLevel(from: 100) == nil, "none after 100")
hi.snooze(level: 95, until: t0.addingTimeInterval(1000))
check(name(hi.evaluate(percent: 96, onAC: true, now: t0.addingTimeInterval(500), muted: false)) == "hold95", "snooze holds")
check(name(hi.evaluate(percent: 96, onAC: true, now: t0.addingTimeInterval(1001), muted: true)) == "hold95", "muted holds")
var lo = Planner(levels: d.levels, direction: .draining)
check(name(lo.evaluate(percent: 50, onAC: false, now: t0, muted: false)) == "clear", "50 clear")
check(name(lo.evaluate(percent: 19, onAC: false, now: t0, muted: false)) == "fire20", "19 fires 20")
check(name(lo.evaluate(percent: 14, onAC: false, now: t0, muted: false)) == "fire15", "14 fires 15")
check(name(lo.evaluate(percent: 9, onAC: false, now: t0, muted: false)) == "fire10", "9 fires 10")
check(name(lo.evaluate(percent: 9, onAC: false, now: t0.addingTimeInterval(61), muted: false)) == "fire10", "10 repeats")
check(name(lo.evaluate(percent: 4, onAC: false, now: t0.addingTimeInterval(70), muted: false)) == "fire5", "4 fires 5")
check(name(lo.evaluate(percent: 4, onAC: true, now: t0.addingTimeInterval(80), muted: false)) == "clear", "AC clears low")
check(lo.nextLevel(from: 12)?.percent == 10, "next after 12 is 10")
// config roundtrip with old file lacking new keys
let old = #"{"pollSeconds":15,"soundEnabled":true,"speechEnabled":true,"allowEmergencySnooze":true,"levels":[]}"#
let c = try! JSONDecoder().decode(Config.self, from: Data(old.utf8))
check(c.unplugLevels.count == 4 && c.menuBarIcon == .bolt, "old config gets defaults")
print(fails == 0 ? "ALL PASS" : "\(fails) FAILED")
