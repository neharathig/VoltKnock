import AppKit
import SwiftUI

/// Everything a view needs to draw one alert, with placeholders already filled in.
struct AlertContent {
    let level: AlertLevel
    let title: String
    let message: String
    let percent: Int
    let isPreview: Bool
    let allowEmergencySnooze: Bool
    var accent: Color { level.style.accent }
}

extension AlertStyle {
    var accent: Color {
        switch self {
        case .banner: return Color(red: 0.91, green: 0.64, blue: 0.09)
        case .bannerWithActions: return Color(red: 0.94, green: 0.49, blue: 0.10)
        case .dialog: return Color(red: 0.90, green: 0.28, blue: 0.18)
        case .fullscreen: return Color(red: 1.0, green: 0.23, blue: 0.19)
        }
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
                IconTile(color: content.accent, symbol: "bolt.fill")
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
                    PillButton(title: "Snooze 3 min", action: onSnooze)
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
                        .overlay(Image(systemName: "bolt.fill").font(.system(size: 20, weight: .bold)).foregroundColor(.white))
                    Text(content.title).font(.system(size: 18, weight: .bold)).foregroundColor(inkColor)
                    Text(content.message)
                        .font(.system(size: 14)).foregroundColor(softInk)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        PillButton(title: "Remind in 1 min", action: onRemind)
                        PillButton(title: "I'm on it", primary: true, action: onClose)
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
        return content.allowEmergencySnooze ? "Hold \u{2325} Option and click to hide for 5 minutes" : ""
    }

    var body: some View {
        let red = content.accent
        ZStack {
            Color(red: 0.20, green: 0.0, blue: 0.0).opacity(0.78)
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
