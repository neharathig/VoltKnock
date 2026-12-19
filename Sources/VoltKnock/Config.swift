import Foundation

/// How loud and intrusive an alert is.
enum AlertStyle: String, Codable {
    /// Small banner in the top-right corner. Auto-dismisses.
    case banner
    /// Banner that stays until clicked, with a snooze button.
    case bannerWithActions
    /// Dialog in the middle of a dimmed screen.
    case dialog
    /// Full-screen red glow. Stays until the charger is connected.
    case fullscreen
}

/// Which way the battery is moving when an alert applies.
enum Direction: String, Hashable {
    /// On battery power, charge falling: low battery alerts.
    case draining
    /// On the charger, charge rising: "unplug now" alerts.
    case filling

    var bannerSnoozeSeconds: Int { self == .draining ? 180 : 600 }
    var dialogRemindSeconds: Int { self == .draining ? 60 : 300 }
    var emergencySnoozeSeconds: Int { self == .draining ? 300 : 1800 }
    var confirmLabel: String { self == .draining ? "I'm on it" : "Unplugging" }
    var symbol: String { self == .draining ? "bolt.fill" : "bolt.slash.fill" }
}

func minutesLabel(_ seconds: Int) -> String { "\(seconds / 60) min" }

/// One step of the escalation ladder.
///
/// `title`, `message` and `speech` may contain `{percent}` and `{remaining}` placeholders.
struct AlertLevel: Codable, Equatable {
    var percent: Int
    var style: AlertStyle
    var title: String
    var message: String
    /// Name of a macOS system sound ("Glass", "Basso", ...) or an absolute path to a sound file.
    var sound: String?
    /// Text spoken aloud. Omit for silence.
    var speech: String?
    /// Re-alert every N seconds while the battery stays at or below this level. Omit to alert once.
    var repeatSeconds: Int?
    /// Close the alert by itself after N seconds (banners only).
    var autoDismissSeconds: Int?
    /// Set to false to keep a level in the file but never fire it. Defaults to true.
    var enabled: Bool?
}

/// What the menu bar item looks like.
enum MenuBarIcon: String, Codable {
    /// A small lightning bolt. Quiet, and does not duplicate the system battery icon.
    case bolt
    /// A battery glyph with the percentage next to it.
    case battery
}

struct Config: Codable, Equatable {
    var menuBarIcon: MenuBarIcon
    /// Safety-net polling interval. Power changes also trigger an immediate check.
    var pollSeconds: Double
    var soundEnabled: Bool
    var speechEnabled: Bool
    /// Lets Option-click hide the full-screen alert for a few minutes, so you never lose work.
    var allowEmergencySnooze: Bool
    /// Low battery alerts, used while running on battery.
    var levels: [AlertLevel]
    /// "Unplug now" alerts, used while the charger is connected.
    var unplugLevels: [AlertLevel]

    init(menuBarIcon: MenuBarIcon, pollSeconds: Double, soundEnabled: Bool, speechEnabled: Bool,
         allowEmergencySnooze: Bool, levels: [AlertLevel], unplugLevels: [AlertLevel]) {
        self.menuBarIcon = menuBarIcon
        self.pollSeconds = pollSeconds
        self.soundEnabled = soundEnabled
        self.speechEnabled = speechEnabled
        self.allowEmergencySnooze = allowEmergencySnooze
        self.levels = levels
        self.unplugLevels = unplugLevels
    }

    /// Settings missing from an older config file fall back to their defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Config.defaults
        menuBarIcon = try c.decodeIfPresent(MenuBarIcon.self, forKey: .menuBarIcon) ?? d.menuBarIcon
        pollSeconds = try c.decodeIfPresent(Double.self, forKey: .pollSeconds) ?? d.pollSeconds
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? d.soundEnabled
        speechEnabled = try c.decodeIfPresent(Bool.self, forKey: .speechEnabled) ?? d.speechEnabled
        allowEmergencySnooze = try c.decodeIfPresent(Bool.self, forKey: .allowEmergencySnooze) ?? d.allowEmergencySnooze
        levels = try c.decodeIfPresent([AlertLevel].self, forKey: .levels) ?? d.levels
        unplugLevels = try c.decodeIfPresent([AlertLevel].self, forKey: .unplugLevels) ?? d.unplugLevels
    }

    static let defaults = Config(
        menuBarIcon: .bolt,
        pollSeconds: 15,
        soundEnabled: true,
        speechEnabled: true,
        allowEmergencySnooze: true,
        levels: [
            AlertLevel(percent: 20, style: .banner,
                       title: "Battery at {percent}%",
                       message: "Please charge your Mac.",
                       sound: "Glass", speech: nil,
                       repeatSeconds: nil, autoDismissSeconds: 8, enabled: nil),
            AlertLevel(percent: 15, style: .bannerWithActions,
                       title: "Battery at {percent}%",
                       message: "{remaining} Plug in soon.",
                       sound: "Funk", speech: "Battery at {percent} percent. Please charge.",
                       repeatSeconds: nil, autoDismissSeconds: nil, enabled: nil),
            AlertLevel(percent: 10, style: .dialog,
                       title: "Plug in your charger",
                       message: "{remaining} Plug in now to avoid losing work.",
                       sound: "Sosumi", speech: "Battery at {percent} percent. Please plug in your charger.",
                       repeatSeconds: 60, autoDismissSeconds: nil, enabled: nil),
            AlertLevel(percent: 5, style: .fullscreen,
                       title: "Plug in now",
                       message: "Goes away when the charger is connected.",
                       sound: "Basso", speech: "Battery critical. Plug in now.",
                       repeatSeconds: 30, autoDismissSeconds: nil, enabled: nil),
        ],
        unplugLevels: [
            AlertLevel(percent: 80, style: .banner,
                       title: "Battery at {percent}%",
                       message: "Good time to unplug.",
                       sound: "Glass", speech: nil,
                       repeatSeconds: nil, autoDismissSeconds: 8, enabled: false),
            AlertLevel(percent: 90, style: .bannerWithActions,
                       title: "Battery at {percent}%",
                       message: "Unplug now to keep your battery healthy.",
                       sound: "Funk", speech: "Battery at {percent} percent. You can unplug the charger now.",
                       repeatSeconds: nil, autoDismissSeconds: nil, enabled: nil),
            AlertLevel(percent: 95, style: .dialog,
                       title: "Unplug your charger",
                       message: "Almost full. Charging past {percent}% wears the battery.",
                       sound: "Sosumi", speech: "Battery at {percent} percent. Please unplug the charger.",
                       repeatSeconds: 300, autoDismissSeconds: nil, enabled: nil),
            AlertLevel(percent: 100, style: .fullscreen,
                       title: "Fully charged. Unplug.",
                       message: "Goes away when the charger is removed.",
                       sound: "Hero", speech: "Battery full. Please unplug the charger.",
                       repeatSeconds: 120, autoDismissSeconds: nil, enabled: nil),
        ]
    )

    /// Sorted, de-duplicated, clamped copy that the rest of the app can rely on.
    func normalized() -> Config {
        var c = self
        c.pollSeconds = max(5, c.pollSeconds)
        var seen = Set<Int>()
        c.levels = c.levels
            .filter { (1...100).contains($0.percent) && seen.insert($0.percent).inserted }
            .sorted { $0.percent > $1.percent }
        if c.levels.isEmpty { c.levels = Config.defaults.levels }
        seen = []
        c.unplugLevels = c.unplugLevels
            .filter { (1...100).contains($0.percent) && seen.insert($0.percent).inserted }
            .sorted { $0.percent < $1.percent }
        return c
    }
}

enum ConfigStore {
    /// `$VOLTKNOCK_CONFIG` if set, otherwise `~/Library/Application Support/VoltKnock/config.json`.
    static var url: URL {
        if let override = ProcessInfo.processInfo.environment["VOLTKNOCK_CONFIG"], !override.isEmpty {
            return URL(fileURLWithPath: (override as NSString).expandingTildeInPath)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("VoltKnock/config.json")
    }

    /// Loads the config. On any problem falls back to defaults and returns a message to show.
    static func load() -> (config: Config, problem: String?) {
        let url = self.url
        guard FileManager.default.fileExists(atPath: url.path) else {
            writeDefaults(to: url)
            return (Config.defaults, nil)
        }
        do {
            let data = try Data(contentsOf: url)
            let config = try JSONDecoder().decode(Config.self, from: data)
            // Older files miss newer settings: write them in so they can be found and edited.
            if let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               raw["unplugLevels"] == nil || raw["menuBarIcon"] == nil {
                write(config, to: url)
            }
            return (config.normalized(), nil)
        } catch {
            return (Config.defaults, "Could not read \(url.lastPathComponent): \(error.localizedDescription). Using defaults.")
        }
    }

    private static func writeDefaults(to url: URL) { write(Config.defaults, to: url) }

    static func save(_ config: Config) { write(config, to: url) }

    private static func write(_ config: Config, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(config).write(to: url)
        } catch {
            FileHandle.standardError.write(Data("VoltKnock: could not write config: \(error)\n".utf8))
        }
    }
}
