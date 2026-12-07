import AppKit
import Foundation

public enum TextCaseStyle: String, CaseIterable, Identifiable, Sendable {
    case uppercase = "UPPERCASE"
    case lowercase = "lowercase"
    case titleCase = "Title Case"
    case camelCase = "camelCase"
    case snakeCase = "snake_case"

    public var id: String { rawValue }
}

public enum QuickActionKind: Equatable, Sendable {
    case pasteDirectly
    case pastePlainText
    case copyOCRText
    case prettyPrintJSON
    case stripURLTracking
    case transformCase(TextCaseStyle)
    case saveImageToDesktop
    case moveToPinBoard(String)
    case deleteItem
}

public struct QuickActionItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let symbolName: String
    public let shortcutHint: String?
    public let kind: QuickActionKind

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        symbolName: String,
        shortcutHint: String? = nil,
        kind: QuickActionKind
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.shortcutHint = shortcutHint
        self.kind = kind
    }
}

/// Executes context-aware `⌘K` Quick Actions: JSON pretty-printing, URL tracking stripping,
/// case conversion, OCR text extraction, image export, and pin board assignment.
public enum QuickActionsEngine {
    public static func availableActions(for clip: ClipItem, boards: [String]) -> [QuickActionItem] {
        var actions: [QuickActionItem] = [
            QuickActionItem(
                id: "paste-direct",
                title: "Paste Directly",
                symbolName: "arrow.turn.down.left",
                shortcutHint: "↵",
                kind: .pasteDirectly
            )
        ]

        if clip.kind != .image {
            actions.append(QuickActionItem(
                id: "paste-plain",
                title: "Paste as Plain Text",
                symbolName: "text.alignleft",
                shortcutHint: "⌘↵",
                kind: .pastePlainText
            ))
        }

        if let ocr = clip.ocrText, !ocr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            actions.append(QuickActionItem(
                id: "copy-ocr",
                title: "Copy Text from Image (OCR)",
                subtitle: "\(ocr.count) chars recognized",
                symbolName: "text.viewfinder",
                kind: .copyOCRText
            ))
        }

        if let text = clip.plainText, ContentClassifier.isValidJSON(text) {
            actions.append(QuickActionItem(
                id: "pretty-json",
                title: "Format / Pretty-Print JSON",
                symbolName: "curlybraces",
                kind: .prettyPrintJSON
            ))
        }

        if clip.kind == .link, let text = clip.plainText {
            let parsed = ContentClassifier.parseURL(text)
            actions.append(QuickActionItem(
                id: "strip-utm",
                title: "Strip URL Tracking Parameters",
                subtitle: parsed?.hasTrackingParameters == true ? "Removes utm_*, fbclid, gclid, si" : "Clean URL",
                symbolName: "sparkles",
                kind: .stripURLTracking
            ))
        }

        if clip.kind != .image, let text = clip.plainText, !text.isEmpty {
            for style in TextCaseStyle.allCases {
                actions.append(QuickActionItem(
                    id: "case-\(style.rawValue)",
                    title: "Transform Case → \(style.rawValue)",
                    symbolName: "textformat",
                    kind: .transformCase(style)
                ))
            }
        }

        if clip.kind == .image, clip.imageFilename != nil {
            actions.append(QuickActionItem(
                id: "save-desktop",
                title: "Save Image to Desktop",
                symbolName: "square.and.arrow.down",
                kind: .saveImageToDesktop
            ))
        }

        let assignableBoards = boards.filter { $0 != "All Pinned" }
        for board in assignableBoards {
            actions.append(QuickActionItem(
                id: "board-\(board)",
                title: "Move to Pin Board: \(board)",
                symbolName: clip.boardName == board && clip.isPinned ? "pin.fill" : "pin",
                kind: .moveToPinBoard(board)
            ))
        }

        actions.append(QuickActionItem(
            id: "delete",
            title: "Delete Item",
            symbolName: "trash",
            shortcutHint: "⌘⌫",
            kind: .deleteItem
        ))

        return actions
    }

    // MARK: - Pure Text Transformations

    public static func prettyPrintJSON(_ rawText: String) -> String? {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let prettyData = try? JSONSerialization.data(
                  withJSONObject: object,
                  options: [.prettyPrinted, .sortedKeys]
              ),
              let formatted = String(data: prettyData, encoding: .utf8) else {
            return nil
        }
        return formatted
    }

    public static func stripTrackingParameters(from urlString: String) -> String {
        ContentClassifier.stripTrackingParameters(from: urlString)
    }

    public static func convertCase(_ text: String, to style: TextCaseStyle) -> String {
        switch style {
        case .uppercase:
            return text.uppercased()
        case .lowercase:
            return text.lowercased()
        case .titleCase:
            return text.localizedCapitalized
        case .camelCase:
            let words = splitIntoWords(text)
            guard let first = words.first else { return text }
            let rest = words.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }
            return ([first.lowercased()] + rest).joined()
        case .snakeCase:
            let words = splitIntoWords(text)
            guard !words.isEmpty else { return text }
            return words.map { $0.lowercased() }.joined(separator: "_")
        }
    }

    private static func splitIntoWords(_ input: String) -> [String] {
        // Insert spaces before uppercase camelCase transitions, then split on non-alphanumerics
        var normalized = ""
        var prevWasLowerOrDigit = false
        for char in input {
            if char.isUppercase && prevWasLowerOrDigit {
                normalized.append(" ")
            }
            normalized.append(char)
            prevWasLowerOrDigit = char.isLowercase || char.isNumber
        }
        return normalized
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    // MARK: - Execution

    @discardableResult
    public static func execute(
        _ action: QuickActionKind,
        on clip: ClipItem,
        storage: StorageEngine = .shared,
        injector: PasteInjector = .shared,
        monitor: ClipboardMonitor = .shared,
        dismissHUD: () -> Void
    ) -> String? {
        switch action {
        case .pasteDirectly:
            _ = injector.paste(clip, plainTextOnly: false, usingMonitor: monitor, dismissHUD: dismissHUD)
            return "Pasted"

        case .pastePlainText:
            _ = injector.paste(clip, plainTextOnly: true, usingMonitor: monitor, dismissHUD: dismissHUD)
            return "Pasted as plain text"

        case .copyOCRText:
            guard let ocr = clip.ocrText, !ocr.isEmpty else { return nil }
            copyStringToPasteboard(ocr, monitor: monitor)
            return "Copied OCR text"

        case .prettyPrintJSON:
            guard let text = clip.plainText,
                  let formatted = prettyPrintJSON(text) else { return nil }
            copyStringToPasteboard(formatted, monitor: monitor)
            return "Copied formatted JSON"

        case .stripURLTracking:
            guard let text = clip.plainText else { return nil }
            let cleaned = stripTrackingParameters(from: text)
            copyStringToPasteboard(cleaned, monitor: monitor)
            return "Copied clean URL"

        case .transformCase(let style):
            guard let text = clip.plainText else { return nil }
            let transformed = convertCase(text, to: style)
            copyStringToPasteboard(transformed, monitor: monitor)
            return "Copied \(style.rawValue)"

        case .saveImageToDesktop:
            guard let filename = clip.imageFilename,
                  let data = storage.loadFullImageData(for: filename),
                  let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first else {
                return nil
            }
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd-HHmmss"
            let outURL = desktopURL.appendingPathComponent("MonoPaste-\(formatter.string(from: Date())).png")
            do {
                try data.write(to: outURL, options: .atomic)
                return "Saved to Desktop"
            } catch {
                NSLog("MonoPaste failed saving image to Desktop: %@", error.localizedDescription)
                return nil
            }

        case .moveToPinBoard(let boardName):
            storage.assignBoard(id: clip.id, boardName: boardName, autoPin: true)
            return "Pinned to \(boardName)"

        case .deleteItem:
            storage.deleteClip(id: clip.id)
            return "Deleted item"
        }
    }

    private static func copyStringToPasteboard(_ string: String, monitor: ClipboardMonitor) {
        monitor.performInternalWrite { pasteboard in
            pasteboard.clearContents()
            pasteboard.setString(string, forType: .string)
        }
    }
}
