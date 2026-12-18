import AppKit
import SwiftUI

/// Everything a view needs to draw one alert, with placeholders already filled in.
struct AlertContent {
    let level: AlertLevel
    let title: String
    let message: String
    let percent: Int
    let direction: Direction
    let isPreview: Bool
    let allowEmergencySnooze: Bool
    var accent: Color { level.style.accent(direction) }
}

extension AlertStyle {
    /// Warm colors (amber to red) for low battery, cool colors (green, blue, violet) for unplug reminders.
    func rgb(_ direction: Direction) -> (Double, Double, Double) {
        switch (direction, self) {
        case (.draining, .banner): return (0.91, 0.64, 0.09)
        case (.draining, .bannerWithActions): return (0.94, 0.49, 0.10)
        case (.draining, .dialog): return (0.90, 0.28, 0.18)
        case (.draining, .fullscreen): return (1.0, 0.23, 0.19)
        case (.filling, .banner): return (0.08, 0.64, 0.55)
        case (.filling, .bannerWithActions): return (0.18, 0.44, 0.86)
        case (.filling, .dialog): return (0.36, 0.25, 0.82)
        case (.filling, .fullscreen): return (0.48, 0.30, 1.0)
        }
    }

    func accent(_ direction: Direction) -> Color {
        let c = rgb(direction)
        return Color(red: c.0, green: c.1, blue: c.2)
    }

    func nsAccent(_ direction: Direction) -> NSColor {
        let c = rgb(direction)
        return NSColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
    }
}

private let inkColor = Color(white: 0.10)
private let softInk = Color(white: 0.28)
private let cardColor = Color(white: 0.96)

private struct PillButton: View {
    let title: String
    var primary = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(primary ? .white : inkColor)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(primary ? inkColor : Color(white: 0.88)))
        }
        .buttonStyle(.plain)
    }
}

private struct IconTile: View {
    let color: Color
    let symbol: String
    var body: some View {
        RoundedRectangle(cornerRadius: 9)
            .fill(color)
            .frame(width: 34, height: 34)
            .overlay(Image(systemName: symbol).font(.system(size: 16, weight: .bold)).foregroundColor(.white))
    }
}

/// Top-right banner (levels `banner` and `bannerWithActions`).
struct BannerView: View {
    let content: AlertContent
    let showActions: Bool
    let onSnooze: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                IconTile(color: content.accent, symbol: content.direction.symbol)
                VStack(alignment: .leading, spacing: 3) {
                    Text(content.title).font(.system(size: 14, weight: .semibold)).foregroundColor(inkColor)
                    Text(content.message)
                        .font(.system(size: 13)).foregroundColor(softInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            if showActions {
                HStack(spacing: 8) {
                    PillButton(title: "Snooze \(minutesLabel(content.direction.bannerSnoozeSeconds))", action: onSnooze)
                    PillButton(title: "OK", primary: true, action: onClose)
                }
            }
        }
        .padding(14)
        .frame(width: 340)
        .background(RoundedRectangle(cornerRadius: 16).fill(cardColor))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .padding(24)
        .contentShape(Rectangle())
        .onTapGesture { if !showActions { onClose() } }
    }
}

/// Centered dialog over a dimmed screen.
struct DialogView: View {
    let content: AlertContent
    let showCard: Bool
    let onRemind: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
            if showCard {
                VStack(spacing: 10) {
                    Circle().fill(content.accent).frame(width: 44, height: 44)
                        .overlay(Image(systemName: content.direction.symbol).font(.system(size: 20, weight: .bold)).foregroundColor(.white))
                    Text(content.title).font(.system(size: 18, weight: .bold)).foregroundColor(inkColor)
                    Text(content.message)
                        .font(.system(size: 14)).foregroundColor(softInk)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        PillButton(title: "Remind in \(minutesLabel(content.direction.dialogRemindSeconds))", action: onRemind)
                        PillButton(title: content.direction.confirmLabel, primary: true, action: onClose)
                    }
                    .padding(.top, 6)
                }
                .padding(22)
                .frame(width: 340)
                .background(RoundedRectangle(cornerRadius: 18).fill(cardColor))
                .shadow(color: .black.opacity(0.4), radius: 24, y: 10)
            }
        }
    }
}

/// Full-screen red glow. No buttons: it leaves when the charger is connected.
struct CriticalView: View {
    let content: AlertContent
    let onEmergencySnooze: () -> Void

    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hint: String {
        if content.isPreview { return "Click anywhere to close this preview" }
        return content.allowEmergencySnooze ? "Hold \u{2325} Option and click to hide for \(content.direction.emergencySnoozeSeconds / 60) minutes" : ""
    }

    var body: some View {
        let red = content.accent
        ZStack {
            (content.direction == .draining ? Color(red: 0.20, green: 0.0, blue: 0.0) : Color(red: 0.07, green: 0.03, blue: 0.20)).opacity(0.78)
            Rectangle().strokeBorder(red, lineWidth: 36).blur(radius: 34).opacity(pulse ? 1.0 : 0.6)
            Rectangle().strokeBorder(red, lineWidth: 5)
            VStack(spacing: 10) {
                Text("\(content.percent)%")
                    .font(.system(size: 190, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text(content.title).font(.system(size: 44, weight: .bold)).foregroundColor(.white)
                Text(content.message).font(.system(size: 20)).foregroundColor(Color(white: 0.92))
            }
            VStack {
                Spacer()
                Text(hint).font(.system(size: 14)).foregroundColor(Color(white: 0.85)).padding(.bottom, 36)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if content.isPreview || (content.allowEmergencySnooze && NSEvent.modifierFlags.contains(.option)) {
                onEmergencySnooze()
            }
        }
        .onAppear {
            if reduceMotion { pulse = true; return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}
