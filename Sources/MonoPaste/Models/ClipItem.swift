import Foundation

/// Represents the classification of a captured clipboard entry.
public enum ClipKind: String, Codable, CaseIterable, Sendable {
    case text
    case link
    case image
    case file

    public var displayName: String {
        switch self {
        case .text: return "Text"
        case .link: return "Link"
        case .image: return "Image"
        case .file: return "File"
        }
    }

    public var symbolName: String {
        switch self {
        case .text: return "doc.text"
        case .link: return "link"
        case .image: return "photo"
        case .file: return "folder"
        }
    }
}

/// Filter tabs supported by the floating HUD.
public enum ClipFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case pinned = "Pinned"
    case text = "Text"
    case links = "Links"
    case images = "Images"

    public var id: String { rawValue }
}

/// Immutable value model representing a single clipboard history item stored in SQLite.
public struct ClipItem: Identifiable, Equatable, Hashable, Sendable {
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
        lastUsedAt: Date? = nil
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
    }

    /// Approximate word count for text/link items.
    public var wordCount: Int {
        guard let text = plainText, !text.isEmpty else { return 0 }
        return text.split { $0.isWhitespace || $0.isNewline }.count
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
