import AVFoundation
import AppKit
import SwiftUI

/// Borderless window that floats above everything, including full-screen apps.
final class AlertPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Shows and hides alert windows, and plays their sound and speech.
final class AlertPresenter {
    /// Identifies one alert: low battery and unplug alerts never clash, even at the same percent.
    struct Key: Hashable {
        let direction: Direction
        let percent: Int
    }

    /// Called when the user snoozes an alert. Not called for previews.
    var onSnooze: ((AlertLevel, Direction, TimeInterval) -> Void)?

    var config: Config

    private var panels: [Key: [AlertPanel]] = [:]
    private var timers: [Key: Timer] = [:]
    private let speech = AVSpeechSynthesizer()
    private var lastSound: NSSound?

    init(config: Config) { self.config = config }

    // MARK: Showing

    func present(level: AlertLevel, direction: Direction, state: BatteryState, isPreview: Bool = false) {
        let key = Key(direction: direction, percent: level.percent)
        play(level, state: state)
        if panels[key] != nil {
            if !isPreview { return }          // repeat of a real alert: sound only
            dismiss(key)
        }

        let content = AlertContent(
            level: level,
            title: fill(level.title, state),
            message: fill(level.message, state),
            percent: state.percent,
            direction: direction,
            isPreview: isPreview,
            allowEmergencySnooze: config.allowEmergencySnooze)

        switch level.style {
        case .banner, .bannerWithActions: showBanner(content, level: level, key: key, isPreview: isPreview)
        case .dialog: showDialog(content, level: level, key: key, isPreview: isPreview)
        case .fullscreen: showCritical(content, level: level, key: key, isPreview: isPreview)
        }

        if let seconds = level.autoDismissSeconds ?? (isPreview && level.style == .fullscreen ? 8 : nil) {
            let t = Timer(timeInterval: TimeInterval(seconds), repeats: false) { [weak self] _ in
                self?.dismiss(key)
            }
            RunLoop.main.add(t, forMode: .common)
            timers[key] = t
        }
    }

    private func showBanner(_ c: AlertContent, level: AlertLevel, key: Key, isPreview: Bool) {
        let view = BannerView(
            content: c,
            showActions: level.style == .bannerWithActions,
            onSnooze: { [weak self] in self?.snooze(level, key, seconds: c.direction.bannerSnoozeSeconds, isPreview: isPreview) },
            onClose: { [weak self] in self?.dismiss(key) })
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        let area = activeScreen().visibleFrame
        let frame = NSRect(x: area.maxX - size.width + 12, y: area.maxY - size.height + 12,
                           width: size.width, height: size.height)
        let panel = makePanel(frame: frame, host: host)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        panels[key] = [panel]
    }

    private func showDialog(_ c: AlertContent, level: AlertLevel, key: Key, isPreview: Bool) {
        let main = activeScreen()
        panels[key] = NSScreen.screens.map { screen in
            let view = DialogView(
                content: c,
                showCard: screen == main,
                onRemind: { [weak self] in self?.snooze(level, key, seconds: c.direction.dialogRemindSeconds, isPreview: isPreview) },
                onClose: { [weak self] in self?.dismiss(key) })
            let panel = makePanel(frame: screen.frame, host: NSHostingView(rootView: view))
            panel.orderFrontRegardless()
            return panel
        }
    }

    private func showCritical(_ c: AlertContent, level: AlertLevel, key: Key, isPreview: Bool) {
        panels[key] = NSScreen.screens.map { screen in
            let view = CriticalView(
                content: c,
                onEmergencySnooze: { [weak self] in self?.snooze(level, key, seconds: c.direction.emergencySnoozeSeconds, isPreview: isPreview) })
            let panel = makePanel(frame: screen.frame, host: NSHostingView(rootView: view))
            panel.orderFrontRegardless()
            return panel
        }
    }

    // MARK: Hiding

    func dismiss(_ key: Key) {
        timers.removeValue(forKey: key)?.invalidate()
        guard let list = panels.removeValue(forKey: key) else { return }
        for p in list {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.15; p.animator().alphaValue = 0 },
                                                 completionHandler: { p.orderOut(nil) })
        }
    }

    /// Closes every alert of `direction` except the one at `percent`.
    func dismiss(direction: Direction, except percent: Int) {
        for key in Array(panels.keys) where key.direction == direction && key.percent != percent { dismiss(key) }
    }

    /// Closes every alert of `direction`, or all alerts when `direction` is nil.
    func dismissAll(direction: Direction? = nil) {
        let keys = panels.keys.filter { direction == nil || $0.direction == direction }
        if direction == nil || !keys.isEmpty { speech.stopSpeaking(at: .immediate) }
        for key in keys { dismiss(key) }
    }

    private func snooze(_ level: AlertLevel, _ key: Key, seconds: Int, isPreview: Bool) {
        dismiss(key)
        if !isPreview { onSnooze?(level, key.direction, TimeInterval(seconds)) }
    }

    // MARK: Helpers

    private func makePanel(frame: NSRect, host: NSView) -> AlertPanel {
        let p = AlertPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .screenSaver
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        p.contentView = host
        p.setFrame(frame, display: true)
        return p
    }

    private func activeScreen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.screens[0]
    }

    private func fill(_ text: String, _ s: BatteryState) -> String {
        text.replacingOccurrences(of: "{percent}", with: String(s.percent))
            .replacingOccurrences(of: "{remaining}", with: s.remainingText)
            .trimmingCharacters(in: .whitespaces)
    }

    private func play(_ level: AlertLevel, state: BatteryState) {
        if config.soundEnabled, let name = level.sound, !name.isEmpty {
            let sound = name.hasPrefix("/") ? NSSound(contentsOfFile: name, byReference: true) : NSSound(named: NSSound.Name(name))
            lastSound?.stop()
            lastSound = sound
            sound?.play()
        }
        if config.speechEnabled, let line = level.speech, !line.isEmpty {
            speech.stopSpeaking(at: .immediate)
            speech.speak(AVSpeechUtterance(string: fill(line, state)))
        }
    }
}
