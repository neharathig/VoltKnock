import AppKit

// Debug flags:
//   --fake-percent N   pretend the battery is at N% and unplugged (to try the alerts without draining)
//   --preview N        show the alert for level N% right after launch (no need to find the menu bar icon)
//   --fake-plugged     together with the above, pretend the charger is connected
var fake: BatteryState?
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--fake-percent"), i + 1 < args.count, let n = Int(args[i + 1]) {
    fake = BatteryState(hasBattery: true, percent: n, onAC: args.contains("--fake-plugged"), minutesRemaining: n * 2)
}

var previewPercent: Int?
if let i = args.firstIndex(of: "--preview"), i + 1 < args.count { previewPercent = Int(args[i + 1]) }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)          // menu bar only, no Dock icon
let controller = AppController(fake: fake)
controller.start()
if let p = previewPercent {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { controller.preview(percent: p) }
}
app.run()
