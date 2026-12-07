import AppKit
import Foundation
import SwiftUI

public struct ContentClassification: Equatable, Sendable {
    public let kind: ClipKind
    public let languageHint: String?
    public let colorHex: String?

    public init(kind: ClipKind, languageHint: String? = nil, colorHex: String? = nil) {
        self.kind = kind
        self.languageHint = languageHint
        self.colorHex = colorHex
    }
}

public struct ParsedURLInfo: Equatable, Sendable {
    public let scheme: String
    public let host: String
    public let cleanPath: String
    public let hasTrackingParameters: Bool
}

/// Intelligent classifier for hex/rgb/hsl colors, JSON/SQL/Shell/source code, and URLs.
public enum ContentClassifier {
    private static let trackingParamPrefixes = ["utm_"]
    private static let trackingParamNames: Set<String> = [
        "fbclid", "gclid", "si", "mc_cid", "mc_eid", "igshid", "_hsenc", "_hsmi", "ref_src", "ref_url"
    ]

    public static func classify(_ rawText: String) -> ContentClassification {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ContentClassification(kind: .text)
        }

        // 1. Color strings (#RRGGBB, #RGB, rgb(), hsl())
        if let hex = parseNormalizedHexColor(trimmed) {
            return ContentClassification(kind: .color, languageHint: "Color", colorHex: hex)
        }

        // 2. Single-line HTTP/HTTPS Links
        if trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
           let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           (scheme == "http" || scheme == "https"),
           url.host != nil {
            return ContentClassification(kind: .link, languageHint: "URL")
        }

        // 3. JSON / SQL / Shell / Code
        if let language = detectCodeLanguage(trimmed) {
            return ContentClassification(kind: .code, languageHint: language)
        }

        return ContentClassification(kind: .text)
    }

    // MARK: - Color Parsing

    /// Parses `#RGB`, `#RRGGBB`, `#RRGGBBAA`, `rgb(...)`, `rgba(...)`, `hsl(...)`, `hsla(...)` into `#RRGGBB`.
    public static func parseNormalizedHexColor(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 64,
              trimmed.rangeOfCharacter(from: .newlines) == nil else {
            return nil
        }

        if trimmed.hasPrefix("#") {
            let hex = String(trimmed.dropFirst())
            let isValidHex = hex.allSatisfy { $0.isHexDigit }
            guard isValidHex else { return nil }
            if hex.count == 3 {
                let chars = Array(hex.uppercased())
                return "#\(chars[0])\(chars[0])\(chars[1])\(chars[1])\(chars[2])\(chars[2])"
            }
            if hex.count == 6 {
                return "#\(hex.uppercased())"
            }
            if hex.count == 8 {
                return "#\(String(hex.prefix(6)).uppercased())"
            }
            return nil
        }

        let lower = trimmed.lowercased()
        if (lower.hasPrefix("rgb(") || lower.hasPrefix("rgba(")) && lower.hasSuffix(")") {
            guard let open = lower.firstIndex(of: "("),
                  let close = lower.lastIndex(of: ")") else { return nil }
            let inside = lower[lower.index(after: open)..<close]
            let parts = inside.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 3 || parts.count == 4,
                  let r = Int(parts[0]), (0...255).contains(r),
                  let g = Int(parts[1]), (0...255).contains(g),
                  let b = Int(parts[2]), (0...255).contains(b) else {
                return nil
            }
            return String(format: "#%02X%02X%02X", r, g, b)
        }

        if (lower.hasPrefix("hsl(") || lower.hasPrefix("hsla(")) && lower.hasSuffix(")") {
            guard let open = lower.firstIndex(of: "("),
                  let close = lower.lastIndex(of: ")") else { return nil }
            let inside = lower[lower.index(after: open)..<close]
            let parts = inside.split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%", with: "")
            }
            guard parts.count == 3 || parts.count == 4,
                  let hRaw = Double(parts[0]),
                  let sPct = Double(parts[1]), (0...100).contains(sPct),
                  let lPct = Double(parts[2]), (0...100).contains(lPct) else {
                return nil
            }
            let (r, g, b) = hslToRGB(h: hRaw, s: sPct / 100.0, l: lPct / 100.0)
            return String(format: "#%02X%02X%02X", r, g, b)
        }

        return nil
    }

    private static func hslToRGB(h: Double, s: Double, l: Double) -> (Int, Int, Int) {
        let hue = ((h.truncatingRemainder(dividingBy: 360.0)) + 360.0).truncatingRemainder(dividingBy: 360.0) / 360.0
        if s == 0 {
            let v = Int(round(l * 255.0))
            return (v, v, v)
        }
        let q = l < 0.5 ? l * (1.0 + s) : l + s - l * s
        let p = 2.0 * l - q
        func hue2rgb(_ tRaw: Double) -> Double {
            var t = tRaw
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6.0 { return p + (q - p) * 6.0 * t }
            if t < 1.0 / 2.0 { return q }
            if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6.0 }
            return p
        }
        let r = Int(round(hue2rgb(hue + 1.0 / 3.0) * 255.0))
        let g = Int(round(hue2rgb(hue) * 255.0))
        let b = Int(round(hue2rgb(hue - 1.0 / 3.0) * 255.0))
        return (max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
    }

    public static func nsColor(fromHex hex: String) -> NSColor? {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }

    // MARK: - URL Parsing & Tracking Stripping

    public static func parseURL(_ rawText: String) -> ParsedURLInfo? {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              let host = components.host else {
            return nil
        }
        let path = components.path.isEmpty ? "/" : components.path
        let hasTracking = (components.queryItems ?? []).contains { isTrackingQueryName($0.name) }
        return ParsedURLInfo(scheme: scheme, host: host, cleanPath: path, hasTrackingParameters: hasTracking)
    }

    public static func stripTrackingParameters(from rawURL: String) -> String {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed) else { return rawURL }
        if let items = components.queryItems {
            let kept = items.filter { !isTrackingQueryName($0.name) }
            components.queryItems = kept.isEmpty ? nil : kept
        }
        return components.string ?? rawURL
    }

    private static func isTrackingQueryName(_ name: String) -> Bool {
        let lower = name.lowercased()
        if trackingParamNames.contains(lower) { return true }
        return trackingParamPrefixes.contains { lower.hasPrefix($0) }
    }

    // MARK: - Code / JSON / SQL / Shell Detection

    public static func isValidJSON(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (trimmed.hasPrefix("{") && trimmed.hasSuffix("}")) ||
              (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")),
              let data = trimmed.data(using: .utf8) else {
            return false
        }
        return (try? JSONSerialization.jsonObject(with: data)) != nil
    }

    public static func detectCodeLanguage(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if isValidJSON(trimmed) {
            return "JSON"
        }

        let upper = trimmed.uppercased()
        let sqlMarkers = ["SELECT ", "INSERT INTO ", "UPDATE ", "DELETE FROM ", "CREATE TABLE ", "ALTER TABLE ", "PRAGMA "]
        if sqlMarkers.contains(where: { upper.hasPrefix($0) || upper.contains("\n\($0)") }) &&
            (upper.contains(" FROM ") || upper.contains(" INTO ") || upper.contains(" SET ") || upper.contains(" TABLE ") || upper.hasPrefix("PRAGMA ")) {
            return "SQL"
        }

        let firstLine = trimmed.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespaces) ?? ""
        let shellPrefixes = ["#!/bin/", "#!/usr/bin/", "git ", "swift ", "docker ", "npm ", "pnpm ", "yarn ", "brew ", "curl ", "shasum ", "gh ", "make ", "export ", "mkdir "]
        if shellPrefixes.contains(where: { firstLine.hasPrefix($0) }) ||
            (trimmed.contains(" | ") && (trimmed.contains("grep ") || trimmed.contains("awk ") || trimmed.contains("jq "))) {
            return "Shell"
        }

        if (trimmed.hasPrefix("<") && trimmed.hasSuffix(">") && trimmed.contains("</")) {
            return "HTML/XML"
        }

        let swiftTokens = ["import Foundation", "import SwiftUI", "import AppKit", "func ", "struct ", "@Published ", "@MainActor", "guard let "]
        if swiftTokens.filter({ trimmed.contains($0) }).count >= 2 || trimmed.hasPrefix("import ") && trimmed.contains("\n") {
            return "Swift"
        }

        let pythonTokens = ["def ", "elif ", "import ", "from ", "__name__", "print("]
        if pythonTokens.filter({ trimmed.contains($0) }).count >= 2 && trimmed.contains(":") {
            return "Python"
        }

        let jsTokens = ["const ", "let ", "function ", "export ", "import ", "=>", "async ", "await "]
        if jsTokens.filter({ trimmed.contains($0) }).count >= 2 && (trimmed.contains("{") || trimmed.contains(";")) {
            return "JavaScript"
        }

        // Generic multi-line code heuristic
        let lines = trimmed.components(separatedBy: .newlines)
        if lines.count >= 2 && (trimmed.contains("{") && trimmed.contains("}")) && (trimmed.contains(";") || trimmed.contains("()") || trimmed.contains("->")) {
            return "Code"
        }

        return nil
    }
}
