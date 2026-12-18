import AppKit
import ServiceManagement

/// The menu bar icon and its dropdown.
final class StatusController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private unowned let app: AppController

    init(app: AppController) {
        self.app = app
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refresh()
    }

    // MARK: Icon

    func refresh() {
        let s = app.lastState
        guard let button = item.button else { return }
        guard s.hasBattery else {
            button.image = nil
            button.title = "No battery"
            return
        }
        switch app.config.menuBarIcon {
        case .battery:
            button.image = Self.icon(percent: s.percent, color: color(for: s))
            button.imagePosition = .imageLeft
            button.title = " \(s.percent)%"
        case .bolt:
            button.image = Self.bolt(tint: alertColor(for: s))
            button.imagePosition = .imageOnly
            button.title = ""
        }
        button.setAccessibilityLabel("Battery \(s.percent) percent")
    }

    /// nil while the battery is healthy or charging, so the bolt stays a plain template icon.
    private func alertColor(for s: BatteryState) -> NSColor? {
        if s.onAC || !app.config.levels.contains(where: { s.percent <= $0.percent }) { return nil }
        return color(for: s)
    }

    private static func bolt(tint: NSColor?) -> NSImage? {
        guard var image = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: "VoltKnock") else { return nil }
        if let tint {
            let config = NSImage.SymbolConfiguration(paletteColors: [tint])
            image = image.withSymbolConfiguration(config) ?? image
            image.isTemplate = false
        } else {
            image.isTemplate = true
        }
        return image
    }

    private func color(for s: BatteryState) -> NSColor {
        if s.onAC { return NSColor(red: 0.18, green: 0.62, blue: 0.27, alpha: 1) }
        let crossed = app.config.levels.filter { s.percent <= $0.percent }
        guard let level = crossed.min(by: { $0.percent < $1.percent }) else {
            return NSColor(red: 0.18, green: 0.62, blue: 0.27, alpha: 1)
        }
        switch level.style {
        case .banner: return NSColor(red: 0.91, green: 0.64, blue: 0.09, alpha: 1)
        case .bannerWithActions: return NSColor(red: 0.94, green: 0.49, blue: 0.10, alpha: 1)
        case .dialog: return NSColor(red: 0.90, green: 0.28, blue: 0.18, alpha: 1)
        case .fullscreen: return NSColor(red: 0.85, green: 0.08, blue: 0.10, alpha: 1)
        }
    }

    private static func icon(percent: Int, color: NSColor) -> NSImage {
        let image = NSImage(size: NSSize(width: 26, height: 12), flipped: false) { _ in
            let body = NSBezierPath(roundedRect: NSRect(x: 0.75, y: 0.75, width: 22, height: 10.5), xRadius: 3, yRadius: 3)
            body.lineWidth = 1.5
            NSColor.labelColor.withAlphaComponent(0.85).setStroke()
            body.stroke()
            NSColor.labelColor.withAlphaComponent(0.85).setFill()
            NSBezierPath(roundedRect: NSRect(x: 23.5, y: 4, width: 2, height: 4), xRadius: 1, yRadius: 1).fill()
            let fillWidth = max(1.5, 17.0 * CGFloat(min(max(percent, 0), 100)) / 100)
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: 3, y: 3, width: fillWidth, height: 6), xRadius: 1.2, yRadius: 1.2).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = app.lastState

        if s.hasBattery {
            menu.addItem(label("Battery \(s.percent)% \u{00B7} \(s.onAC ? "charging / plugged in" : "on battery")"))
            if app.isMuted, let until = app.muteUntil {
                let f = DateFormatter(); f.timeStyle = .short
                menu.addItem(label("Muted until \(f.string(from: until))"))
            } else if s.onAC {
                menu.addItem(label("No alerts while plugged in"))
            } else if let next = app.nextLevel() {
                menu.addItem(label("Next alert at \(next.percent)%"))
            }
        } else {
            menu.addItem(label("No battery found"))
        }
        menu.addItem(.separator())

        if app.isMuted {
            menu.addItem(action("Unmute alerts", #selector(unmute)))
        } else {
            menu.addItem(action("Mute alerts for 10 minutes", #selector(mute)))
        }

        let preview = NSMenuItem(title: "Preview alert", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for level in app.config.levels {
            let i = action("\(level.percent)%  \u{2013}  \(level.title.replacingOccurrences(of: "{percent}", with: String(level.percent)))",
                           #selector(previewLevel(_:)))
            i.representedObject = level.percent
            sub.addItem(i)
        }
        preview.submenu = sub
        menu.addItem(preview)
        menu.addItem(.separator())

        let login = action("Launch at login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(action("Open config file\u{2026}", #selector(openConfig)))
        menu.addItem(action("Reload config", #selector(reload)))
        menu.addItem(.separator())
        menu.addItem(action("Quit VoltKnock", #selector(quit), key: "q"))
    }

    private func label(_ title: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }

    private func action(_ title: String, _ sel: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: key)
        i.target = self
        return i
    }

    @objc private func mute() { app.mute(minutes: 10) }
    @objc private func unmute() { app.unmute() }
    @objc private func reload() { app.reloadConfig() }
    @objc private func quit() { app.quit() }

    @objc private func previewLevel(_ sender: NSMenuItem) {
        guard let percent = sender.representedObject as? Int,
              let level = app.config.levels.first(where: { $0.percent == percent }) else { return }
        app.preview(level)
    }

    @objc private func openConfig() {
        let url = ConfigStore.url
        if !NSWorkspace.shared.open(url) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not change launch at login"
            alert.informativeText = "This only works when VoltKnock runs as an installed app (see README).\n\(error.localizedDescription)"
            alert.runModal()
        }
    }
}
