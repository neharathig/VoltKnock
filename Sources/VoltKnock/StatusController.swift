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
        if app.stopped {
            button.image = Self.bolt(tint: nil)
            button.imagePosition = .imageOnly
            button.title = ""
            button.alphaValue = 0.45
            button.setAccessibilityLabel("VoltKnock stopped")
            return
        }
        button.alphaValue = 1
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

    /// nil while nothing has fired, so the bolt stays a plain template icon.
    private func alertColor(for s: BatteryState) -> NSColor? {
        guard let (level, direction) = app.reachedLevel() else { return nil }
        return level.style.nsAccent(direction)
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
        alertColor(for: s) ?? NSColor(red: 0.18, green: 0.62, blue: 0.27, alpha: 1)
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

        if app.stopped {
            menu.addItem(label("VoltKnock is stopped"))
            menu.addItem(action("Start VoltKnock", #selector(start)))
            menu.addItem(.separator())
            menu.addItem(action("Quit completely", #selector(quit)))
            return
        }

        if s.hasBattery {
            menu.addItem(label("Battery \(s.percent)% \u{00B7} \(s.onAC ? "charging / plugged in" : "on battery")"))
            if app.isMuted, let until = app.muteUntil {
                let f = DateFormatter(); f.timeStyle = .short
                menu.addItem(label("Muted until \(f.string(from: until))"))
            } else if let next = app.nextLevel() {
                menu.addItem(label(s.onAC ? "Next unplug reminder at \(next.percent)%" : "Next alert at \(next.percent)%"))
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
        sub.addItem(label("Low battery"))
        for level in app.config.levels { sub.addItem(previewItem(level, .draining)) }
        sub.addItem(.separator())
        sub.addItem(label("Unplug reminders"))
        for level in app.config.unplugLevels { sub.addItem(previewItem(level, .filling)) }
        preview.submenu = sub
        menu.addItem(preview)
        menu.addItem(.separator())

        menu.addItem(settingsItem())
        let login = action("Launch at login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(action("Open config file\u{2026}", #selector(openConfig)))
        menu.addItem(action("Reload config", #selector(reload)))
        menu.addItem(.separator())
        menu.addItem(action("Stop VoltKnock", #selector(stop), key: "q"))
        menu.addItem(action("Quit completely", #selector(quit)))
    }

    // MARK: Settings

    private func settingsItem() -> NSMenuItem {
        let parent = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        let c = app.config

        let icon = NSMenuItem(title: "Menu bar icon", action: nil, keyEquivalent: "")
        let iconMenu = NSMenu()
        for (title, value) in [("Bolt", MenuBarIcon.bolt), ("Battery with percent", .battery)] {
            let i = action(title, #selector(setIcon(_:)))
            i.representedObject = value.rawValue
            i.state = c.menuBarIcon == value ? .on : .off
            iconMenu.addItem(i)
        }
        icon.submenu = iconMenu
        sub.addItem(icon)

        let sound = action("Sound", #selector(toggleSound)); sound.state = c.soundEnabled ? .on : .off
        let speech = action("Spoken warnings", #selector(toggleSpeech)); speech.state = c.speechEnabled ? .on : .off
        sub.addItem(sound); sub.addItem(speech)
        sub.addItem(.separator())

        sub.addItem(label("Low battery levels"))
        for (idx, l) in c.levels.enumerated() { sub.addItem(levelToggle(l, idx, filling: false)) }
        sub.addItem(label("Unplug reminders"))
        for (idx, l) in c.unplugLevels.enumerated() { sub.addItem(levelToggle(l, idx, filling: true)) }
        parent.submenu = sub
        return parent
    }

    private func levelToggle(_ level: AlertLevel, _ index: Int, filling: Bool) -> NSMenuItem {
        let i = action("\(level.percent)%", #selector(toggleLevel(_:)))
        i.representedObject = [filling ? 1 : 0, index]
        i.state = (level.enabled ?? true) ? .on : .off
        return i
    }

    @objc private func setIcon(_ s: NSMenuItem) {
        guard let raw = s.representedObject as? String, let v = MenuBarIcon(rawValue: raw) else { return }
        app.updateConfig { $0.menuBarIcon = v }
    }
    @objc private func toggleSound() { app.updateConfig { $0.soundEnabled.toggle() } }
    @objc private func toggleSpeech() { app.updateConfig { $0.speechEnabled.toggle() } }
    @objc private func toggleLevel(_ s: NSMenuItem) {
        guard let p = s.representedObject as? [Int], p.count == 2 else { return }
        app.updateConfig { c in
            if p[0] == 1, c.unplugLevels.indices.contains(p[1]) {
                c.unplugLevels[p[1]].enabled = !(c.unplugLevels[p[1]].enabled ?? true)
            } else if p[0] == 0, c.levels.indices.contains(p[1]) {
                c.levels[p[1]].enabled = !(c.levels[p[1]].enabled ?? true)
            }
        }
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
    @objc private func stop() { app.stopMonitoring() }
    @objc private func start() { app.startMonitoring() }

    private func previewItem(_ level: AlertLevel, _ direction: Direction) -> NSMenuItem {
        let title = level.title.replacingOccurrences(of: "{percent}", with: String(level.percent))
        let off = (level.enabled ?? true) ? "" : " (off)"
        let i = action("\(level.percent)%  \u{2013}  \(title)\(off)", #selector(previewLevel(_:)))
        i.representedObject = PreviewRequest(level: level, direction: direction)
        return i
    }

    private final class PreviewRequest: NSObject {
        let level: AlertLevel
        let direction: Direction
        init(level: AlertLevel, direction: Direction) { self.level = level; self.direction = direction }
    }

    @objc private func previewLevel(_ sender: NSMenuItem) {
        guard let request = sender.representedObject as? PreviewRequest else { return }
        app.preview(request.level, direction: request.direction)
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
