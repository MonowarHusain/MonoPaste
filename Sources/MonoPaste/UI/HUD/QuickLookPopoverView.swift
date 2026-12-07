import AppKit
import SwiftUI

/// Floating Spacebar Quick Look inspection overlay for full-resolution images, OCR text,
/// syntax-tinted code, hex color swatches, and parsed URL components.
public struct QuickLookPopoverView: View {
    @Environment(\.colorScheme) private var colorScheme

    public let clip: ClipItem
    public let onClose: () -> Void
    public let onPaste: () -> Void
    public let onCopyOCR: () -> Void
    public let onStripTracking: () -> Void

    public init(
        clip: ClipItem,
        onClose: @escaping () -> Void,
        onPaste: @escaping () -> Void,
        onCopyOCR: @escaping () -> Void,
        onStripTracking: @escaping () -> Void
    ) {
        self.clip = clip
        self.onClose = onClose
        self.onPaste = onPaste
        self.onCopyOCR = onCopyOCR
        self.onStripTracking = onStripTracking
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(colorScheme == .dark ? 0.55 : 0.25)
                .onTapGesture(perform: onClose)

            VStack(spacing: 0) {
                headerBar

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        detailBody
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Divider()

                footerBar
            }
            .frame(width: 610, height: 390)
            .background(MonoTheme.elevatedCardColor(for: colorScheme))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: Color.black.opacity(0.32), radius: 24, y: 10)
        }
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            Image(systemName: clip.kind.symbolName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(MonoTheme.accentBlue)

            Text("Quick Look · \(clip.languageHint ?? clip.kind.displayName)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))

            if let appName = clip.sourceAppName {
                Text("from \(appName)")
                    .font(.system(size: 11.5))
                    .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
            }

            Spacer()

            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 15))
                    .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
            }
            .buttonStyle(.plain)
            .help("Close Quick Look (Space / Esc)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var detailBody: some View {
        switch clip.kind {
        case .image:
            imageQuickLook
        case .link:
            linkQuickLook
        case .color:
            colorQuickLook
        case .code:
            codeQuickLook
        case .text, .file:
            textQuickLook
        }
    }

    @ViewBuilder
    private var imageQuickLook: some View {
        if let filename = clip.imageFilename,
           let fullImage = StorageEngine.shared.loadFullImage(for: filename) {
            VStack(alignment: .leading, spacing: 12) {
                Image(nsImage: fullImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: 220)
                    .background(MonoTheme.secondaryFillColor(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                HStack(spacing: 12) {
                    if let label = clip.plainText {
                        Text(label)
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    }
                    Text("·")
                    Text(clip.formattedByteSize)
                        .font(.system(size: 11.5, design: .monospaced))
                }
                .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))

                if let ocr = clip.ocrText, !ocr.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("Extracted Text (On-Device Vision OCR)", systemImage: "text.viewfinder")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(MonoTheme.accentBlue)
                            Spacer()
                            Button("Copy Text from Image", action: onCopyOCR)
                                .buttonStyle(.plain)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(MonoTheme.accentBlue)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }

                        Text(ocr)
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(MonoTheme.secondaryFillColor(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var linkQuickLook: some View {
        let raw = clip.plainText ?? ""
        if let parsed = ContentClassifier.parseURL(raw) {
            VStack(alignment: .leading, spacing: 10) {
                infoRow(label: "Scheme", value: parsed.scheme.uppercased())
                infoRow(label: "Domain", value: parsed.host)
                infoRow(label: "Path", value: parsed.cleanPath)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Full URL")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    Text(raw)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(MonoTheme.accentBlue)
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MonoTheme.secondaryFillColor(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }

                if parsed.hasTrackingParameters {
                    HStack {
                        Label("Tracking query parameters detected (utm_*, fbclid, gclid, si)", systemImage: "sparkles")
                            .font(.system(size: 11.5, weight: .medium))
                        Spacer()
                        Button("Strip Tracking & Copy", action: onStripTracking)
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(MonoTheme.accentBlue)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .padding(10)
                    .background(MonoTheme.accentBlue.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        } else {
            textQuickLook
        }
    }

    @ViewBuilder
    private var colorQuickLook: some View {
        let hex = clip.colorHex ?? clip.plainText ?? "#007AFF"
        let nsColor = ContentClassifier.nsColor(fromHex: hex) ?? .systemBlue
        VStack(alignment: .leading, spacing: 14) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: nsColor))
                .frame(height: 110)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                )

            infoRow(label: "Normalized Hex", value: hex)
            infoRow(label: "Original Value", value: clip.plainText ?? hex)
            if let rgb = nsColor.usingColorSpace(.sRGB) {
                let r = Int(round(rgb.redComponent * 255))
                let g = Int(round(rgb.greenComponent * 255))
                let b = Int(round(rgb.blueComponent * 255))
                infoRow(label: "sRGB", value: "rgb(\(r), \(g), \(b))")
            }
        }
    }

    private var codeQuickLook: some View {
        let code = clip.plainText ?? ""
        return VStack(alignment: .leading, spacing: 10) {
            Text(Self.highlightSyntax(code, isDark: colorScheme == .dark))
                .font(.system(size: 12.5, design: .monospaced))
                .textSelection(.enabled)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MonoTheme.secondaryFillColor(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private var textQuickLook: some View {
        Text(clip.plainText ?? "")
            .font(.system(size: 13, design: clip.kind == .file ? .monospaced : .default))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                .frame(width: 115, alignment: .leading)
            Text(value)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))
                .textSelection(.enabled)
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(MonoTheme.secondaryFillColor(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private var footerBar: some View {
        HStack(spacing: 10) {
            Text("\(clip.charCount) chars · \(clip.wordCount) words · \(clip.lineCount) lines · \(clip.formattedByteSize)")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
            Spacer()
            KeycapBadge("Space", label: "Close")
            Button("Paste ↵", action: onPaste)
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(MonoTheme.accentBlue)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    /// Lightweight native syntax highlighter for JSON keys, SQL/Swift/JS keywords, and strings.
    private static func highlightSyntax(_ code: String, isDark: Bool) -> AttributedString {
        var attr = AttributedString(code)
        let keywordColor = Color(nsColor: isDark ? NSColor(srgbRed: 0.35, green: 0.68, blue: 1.0, alpha: 1.0) : NSColor(srgbRed: 0.0, green: 0.38, blue: 0.85, alpha: 1.0))
        let stringColor = Color(nsColor: isDark ? NSColor(srgbRed: 0.98, green: 0.56, blue: 0.45, alpha: 1.0) : NSColor(srgbRed: 0.76, green: 0.14, blue: 0.11, alpha: 1.0))

        let patterns: [(String, Color)] = [
            ("\"(?:\\\\.|[^\"\\\\])*\"", stringColor),
            ("\\b(SELECT|FROM|WHERE|ORDER BY|GROUP BY|INSERT|INTO|UPDATE|SET|DELETE|CREATE|TABLE|PRAGMA|LIMIT|AND|OR|func|struct|class|enum|let|var|const|import|return|guard|async|await|def|if|else)\\b", keywordColor)
        ]

        for (pattern, color) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                let nsRange = NSRange(code.startIndex..<code.endIndex, in: code)
                for match in regex.matches(in: code, range: nsRange) {
                    if let swiftRange = Range(match.range, in: code),
                       let attrStart = AttributedString.Index(swiftRange.lowerBound, within: attr),
                       let attrEnd = AttributedString.Index(swiftRange.upperBound, within: attr) {
                        attr[attrStart..<attrEnd].foregroundColor = color
                    }
                }
            }
        }
        return attr
    }
}
