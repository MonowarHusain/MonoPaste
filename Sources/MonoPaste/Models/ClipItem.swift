import Foundation

/// Represents the classification of a captured clipboard entry.
public enum ClipKind: String, Codable, CaseIterable, Sendable {
    case text
    case code
    case link
    case image
    case file
    case color

    public var displayName: String {
        switch self {
        case .text: return "Text"
        case .code: return "Code"
        case .link: return "Link"
        case .image: return "Image"
        case .file: return "File"
        case .color: return "Color"
        }
    }

    public var symbolName: String {
        switch self {
        case .text: return "doc.text"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .link: return "link"
        case .image: return "photo"
        case .file: return "folder"
        case .color: return "paintpalette"
        }
    }
}

/// Filter tabs supported by the floating HUD.
public enum ClipFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case pinned = "Pinned"
    case text = "Text"
    case code = "Code"
    case links = "Links"
    case images = "Images"
    case colors = "Colors"

    public var id: String { rawValue }
}

/// Immutable value model representing a single clipboard history item stored in SQLite.
public struct ClipItem: Identifiable, Equatable, Hashable, Codable, Sendable {
    public let id: UUID
    public let contentHash: String
    public let kind: ClipKind
    public let plainText: String?
    public let imageFilename: String?
    public let sourceBundleID: String?
    public let sourceAppName: String?
    public var isPinned: Bool
    public let charCount: Int
    public let createdAt: Date
    public var lastUsedAt: Date
    public var ocrText: String?
    public var boardName: String
    public var languageHint: String?
    public var colorHex: String?
    public var byteSize: Int

    public init(
        id: UUID = UUID(),
        contentHash: String,
        kind: ClipKind,
        plainText: String? = nil,
        imageFilename: String? = nil,
        sourceBundleID: String? = nil,
        sourceAppName: String? = nil,
        isPinned: Bool = false,
        charCount: Int? = nil,
        createdAt: Date = Date(),
        lastUsedAt: Date? = nil,
        ocrText: String? = nil,
        boardName: String = "General",
        languageHint: String? = nil,
        colorHex: String? = nil,
        byteSize: Int? = nil
    ) {
        self.id = id
        self.contentHash = contentHash
        self.kind = kind
        self.plainText = plainText
        self.imageFilename = imageFilename
        self.sourceBundleID = sourceBundleID
        self.sourceAppName = sourceAppName
        self.isPinned = isPinned
        self.charCount = charCount ?? plainText?.count ?? 0
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt ?? createdAt
        self.ocrText = ocrText
        self.boardName = boardName
        self.languageHint = languageHint
        self.colorHex = colorHex
        self.byteSize = byteSize ?? (plainText?.utf8.count ?? 0)
    }

    /// Approximate word count for text/code/link items.
    public var wordCount: Int {
        guard let text = plainText, !text.isEmpty else { return 0 }
        return text.split { $0.isWhitespace || $0.isNewline }.count
    }

    /// Line count for text/code items.
    public var lineCount: Int {
        guard let text = plainText, !text.isEmpty else { return 0 }
        return text.components(separatedBy: .newlines).count
    }

    /// Human-readable file or payload size.
    public var formattedByteSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(max(0, byteSize)), countStyle: .file)
    }

    /// Single-line compact preview for list rows.
    public var compactPreview: String {
        if kind == .image {
            return plainText?.isEmpty == false ? plainText! : "Image Clip"
        }
        guard let text = plainText else { return "Empty Clip" }
        let collapsed = text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if collapsed.isEmpty { return "(Whitespace)" }
        if collapsed.count > 180 {
            return String(collapsed.prefix(180)) + "…"
        }
        return collapsed
    }
}
