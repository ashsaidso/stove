import AppKit

/// Colors, fonts and small formatting helpers shared by the panel.
enum Style {
    static let background = NSColor(srgbRed: 0.086, green: 0.086, blue: 0.090, alpha: 0.98)
    static let raised = NSColor(srgbRed: 0.137, green: 0.137, blue: 0.145, alpha: 1)
    static let primary = NSColor(srgbRed: 0.965, green: 0.953, blue: 0.933, alpha: 1)
    static let secondary = primary.withAlphaComponent(0.68)
    static let tertiary = primary.withAlphaComponent(0.42)
    static let hairline = NSColor.white.withAlphaComponent(0.07)

    /// A turn in progress.
    static let live = NSColor(srgbRed: 0.776, green: 0.957, blue: 0.392, alpha: 1)
    /// The turn ended, but agents or background commands it started are still running.
    static let backgroundWork = NSColor(srgbRed: 0.66, green: 0.62, blue: 1.0, alpha: 1)
    static let needsYou = NSColor(srgbRed: 1.0, green: 0.478, blue: 0.290, alpha: 1)
    static let heart = NSColor(srgbRed: 1.0, green: 0.30, blue: 0.36, alpha: 1)

    static func text(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        .systemFont(ofSize: size, weight: weight)
    }

    static func mono(_ size: CGFloat, _ weight: NSFont.Weight = .semibold) -> NSFont {
        .monospacedSystemFont(ofSize: size, weight: weight)
    }

    /// A stable color per project, derived from its folder path (FNV-1a hash → hue). Quick chats are grey.
    static func color(forProject key: String) -> NSColor {
        if key == "quick" { return NSColor(white: 0.72, alpha: 1) }
        var hash: UInt32 = 2_166_136_261
        for unit in key.utf16 {
            hash ^= UInt32(unit)
            hash = hash &* 16_777_619
        }
        return NSColor(hue: CGFloat(hash % 360) / 360, saturation: 0.6, brightness: 1, alpha: 1)
    }

    /// "now", "5m", "2h", "yesterday", "3d", then a short date.
    static func ago(_ date: Date, now: Date) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "now" }
        if seconds < 3600 { return "\(Int(seconds / 60))m" }
        if seconds < 86400 { return "\(Int(seconds / 3600))h" }
        let days = Int(seconds / 86400)
        if days == 1 { return "yesterday" }
        if days < 7 { return "\(days)d" }
        return date.formatted(.dateTime.day().month(.abbreviated)).lowercased()
    }
}
