import AppKit
import SwiftUI

/// Adaptive Native macOS Utilitarian design tokens matching Light (#FBFBFD) and Dark (#0B0B0D) modes.
public enum MonoTheme {
    public static let accentBlue = Color(nsColor: NSColor(srgbRed: 0.0, green: 0.478, blue: 1.0, alpha: 1.0)) // #007AFF

    public static func surfaceColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0x0B / 255.0, green: 0x0B / 255.0, blue: 0x0D / 255.0).opacity(0.76) // #0B0B0D vibrancy tint
            : Color(red: 0xFB / 255.0, green: 0xFB / 255.0, blue: 0xFD / 255.0).opacity(0.80) // #FBFBFD vibrancy tint
    }

    public static func innerHighlightColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.14)
            : Color.white.opacity(0.65)
    }

    public static func elevatedCardColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0x14 / 255.0, green: 0x14 / 255.0, blue: 0x17 / 255.0) // #141417
            : Color.white // #FFFFFF
    }

    public static func secondaryFillColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.05)
            : Color.black.opacity(0.04)
    }

    public static func hairlineBorderColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.10)
            : Color.black.opacity(0.08)
    }

    public static func primaryTextColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(white: 0.95)
            : Color(white: 0.09)
    }

    public static func secondaryTextColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(white: 0.58)
            : Color(white: 0.42)
    }

    public static func relativeTimeString(from date: Date) -> String {
        let seconds = Int(Date().timeIntervalSince(date))
        if seconds < 5 { return "just now" }
        if seconds < 60 { return "\(seconds)s ago" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m ago" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h ago" }
        let days = hours / 24
        if days < 7 { return "\(days)d ago" }
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}

/// Crisp macOS-style monospace keycap pill for keyboard hint bars.
public struct KeycapBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    let keys: String
    let label: String?

    public init(_ keys: String, label: String? = nil) {
        self.keys = keys
        self.label = label
    }

    public var body: some View {
        HStack(spacing: 4) {
            Text(keys)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(MonoTheme.elevatedCardColor(for: colorScheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

            if let label {
                Text(label)
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
            }
        }
    }
}
