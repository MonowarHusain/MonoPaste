import AppKit
import CryptoKit
import Foundation
import ImageIO
import SQLite3
import UniformTypeIdentifiers

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public extension Notification.Name {
    static let monoPasteClipsDidChange = Notification.Name("com.imono.monopaste.clipsDidChange")
}

/// Native SQLite3 persistence engine and disk-backed image manager.
/// Stores metadata in WAL-mode SQLite and full/thumbnail PNGs on disk so memory stays flat.
public final class StorageEngine {
    public static let shared = StorageEngine()

    public let baseDirectory: URL
    public let databaseURL: URL
    public let imagesDirectory: URL

    private let queue = DispatchQueue(label: "com.imono.monopaste.storage", qos: .userInitiated)
    private var db: OpaquePointer?

    /// Creates a storage engine rooted at `baseDirectory` (defaults to `~/Library/Application Support/MonoPaste`).
    public init(baseDirectory: URL? = nil) {
        let resolvedBase: URL
        if let baseDirectory {
            resolvedBase = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            resolvedBase = appSupport.appendingPathComponent("MonoPaste", isDirectory: true)
        }

        self.baseDirectory = resolvedBase
        self.databaseURL = resolvedBase.appendingPathComponent("monopaste.sqlite")
        self.imagesDirectory = resolvedBase.appendingPathComponent("images", isDirectory: true)

        prepareDirectories()
        openDatabase()
        createSchema()
    }

    deinit {
        queue.sync {
            if let db {
                sqlite3_close(db)
                self.db = nil
            }
        }
    }

    // MARK: - Hashing

    public static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func sha256Hex(of string: String) -> String {
        sha256Hex(of: Data(string.utf8))
    }

    // MARK: - Image Paths & Disk Management

    public func fullImageURL(for imageFilename: String) -> URL {
        imagesDirectory.appendingPathComponent(imageFilename)
    }

    public func thumbnailFilename(for imageFilename: String) -> String {
        let stem = (imageFilename as NSString).deletingPathExtension
        return "\(stem)_thumb.png"
    }

    public func thumbnailURL(for imageFilename: String) -> URL {
        imagesDirectory.appendingPathComponent(thumbnailFilename(for: imageFilename))
    }

    public func loadThumbnail(for imageFilename: String) -> NSImage? {
        let thumbURL = thumbnailURL(for: imageFilename)
        if let image = NSImage(contentsOf: thumbURL) {
            return image
        }
        return NSImage(contentsOf: fullImageURL(for: imageFilename))
    }

    public func loadFullImage(for imageFilename: String) -> NSImage? {
        NSImage(contentsOf: fullImageURL(for: imageFilename))
    }

    public func loadFullImageData(for imageFilename: String) -> Data? {
        try? Data(contentsOf: fullImageURL(for: imageFilename))
    }

    // MARK: - CRUD & Deduplication

    /// Inserts a new text/link/file clip or updates `last_used_at` if its hash matches the latest entry.
    @discardableResult
    public func saveTextClip(
        kind: ClipKind,
        plainText: String,
        sourceBundleID: String?,
        sourceAppName: String?,
        maxUnpinnedCount: Int = 200
    ) -> ClipItem? {
        let contentHash = Self.sha256Hex(of: "\(kind.rawValue)::\(plainText)")
        let now = Date()

        let result: ClipItem? = queue.sync {
            if let latest = fetchLatestClipLocked(), latest.contentHash == contentHash {
                updateLastUsedLocked(id: latest.id, date: now)
                var updated = latest
                updated.lastUsedAt = now
                return updated
            }

            let item = ClipItem(
                id: UUID(),
                contentHash: contentHash,
                kind: kind,
                plainText: plainText,
                imageFilename: nil,
                sourceBundleID: sourceBundleID,
                sourceAppName: sourceAppName,
                isPinned: false,
                charCount: plainText.count,
                createdAt: now,
                lastUsedAt: now
            )

            guard insertClipLocked(item) else { return nil }
            pruneUnpinnedLocked(maxCount: maxUnpinnedCount)
            return item
        }

        if result != nil {
            notifyChange()
        }
        return result
    }

    /// Saves a PNG image clip (full PNG + 240px thumbnail) or deduplicates against the latest clip.
    @discardableResult
    public func saveImageClip(
        pngData: Data,
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil,
        sourceBundleID: String?,
        sourceAppName: String?,
        maxUnpinnedCount: Int = 200
    ) -> ClipItem? {
        let contentHash = Self.sha256Hex(of: pngData)
        let now = Date()

        let result: ClipItem? = queue.sync {
            if let latest = fetchLatestClipLocked(), latest.contentHash == contentHash {
                updateLastUsedLocked(id: latest.id, date: now)
                var updated = latest
                updated.lastUsedAt = now
                return updated
            }

            let id = UUID()
            let filename = "\(id.uuidString).png"
            guard writeImageAndThumbnail(pngData: pngData, filename: filename) else {
                return nil
            }

            let label: String
            if let w = pixelWidth, let h = pixelHeight, w > 0, h > 0 {
                label = "Image \(w)×\(h)"
            } else {
                label = "Image Clip"
            }

            let item = ClipItem(
                id: id,
                contentHash: contentHash,
                kind: .image,
                plainText: label,
                imageFilename: filename,
                sourceBundleID: sourceBundleID,
                sourceAppName: sourceAppName,
                isPinned: false,
                charCount: 0,
                createdAt: now,
                lastUsedAt: now
            )

            guard insertClipLocked(item) else {
                deleteImageFiles(for: filename)
                return nil
            }
            pruneUnpinnedLocked(maxCount: maxUnpinnedCount)
            return item
        }

        if result != nil {
            notifyChange()
        }
        return result
    }

    public func fetchClips(
        filter: ClipFilter = .all,
        searchQuery: String = "",
        limit: Int = 500
    ) -> [ClipItem] {
        queue.sync {
            var clauses: [String] = []
            var bindings: [Any] = []

            switch filter {
            case .all:
                break
            case .pinned:
                clauses.append("is_pinned = 1")
            case .text:
                clauses.append("kind = ?")
                bindings.append(ClipKind.text.rawValue)
            case .links:
                clauses.append("kind = ?")
                bindings.append(ClipKind.link.rawValue)
            case .images:
                clauses.append("kind = ?")
                bindings.append(ClipKind.image.rawValue)
            }

            let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedQuery.isEmpty {
                clauses.append("(plain_text LIKE ? OR source_app_name LIKE ?)")
                let pattern = "%\(trimmedQuery)%"
                bindings.append(pattern)
                bindings.append(pattern)
            }

            let whereSQL = clauses.isEmpty ? "" : "WHERE " + clauses.joined(separator: " AND ")
            let sql = """
            SELECT id, content_hash, kind, plain_text, image_filename, source_bundle_id, source_app_name,
                   is_pinned, char_count, created_at, last_used_at
            FROM clips
            \(whereSQL)
            ORDER BY is_pinned DESC, last_used_at DESC
            LIMIT ?;
            """
            bindings.append(limit)

            return executeSelectLocked(sql: sql, bindings: bindings)
        }
    }

    public func latestClip() -> ClipItem? {
        queue.sync { fetchLatestClipLocked() }
    }

    @discardableResult
    public func togglePin(id: UUID) -> ClipItem? {
        let updated: ClipItem? = queue.sync {
            guard var item = fetchClipLocked(id: id) else { return nil }
            let newPinned = !item.isPinned
            let sql = "UPDATE clips SET is_pinned = ? WHERE id = ?;"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int(stmt, 1, newPinned ? 1 : 0)
            sqlite3_bind_text(stmt, 2, id.uuidString, -1, SQLITE_TRANSIENT)
            guard sqlite3_step(stmt) == SQLITE_DONE else { return nil }
            item.isPinned = newPinned
            return item
        }
        if updated != nil {
            notifyChange()
        }
        return updated
    }

    public func touchClip(id: UUID) {
        let now = Date()
        queue.sync {
            updateLastUsedLocked(id: id, date: now)
        }
        notifyChange()
    }

    public func deleteClip(id: UUID) {
        queue.sync {
            if let item = fetchClipLocked(id: id), let filename = item.imageFilename {
                deleteImageFiles(for: filename)
            }
            let sql = "DELETE FROM clips WHERE id = ?;"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, id.uuidString, -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
        }
        notifyChange()
    }

    public func clearUnpinned() {
        queue.sync {
            let imagesToDelete = fetchImageFilenamesLocked(whereClause: "is_pinned = 0")
            executeSimpleSQL("DELETE FROM clips WHERE is_pinned = 0;")
            for filename in imagesToDelete {
                deleteImageFiles(for: filename)
            }
        }
        notifyChange()
    }

    public func wipeAll() {
        queue.sync {
            executeSimpleSQL("DELETE FROM clips;")
            if let files = try? FileManager.default.contentsOfDirectory(at: imagesDirectory, includingPropertiesForKeys: nil) {
                for file in files {
                    try? FileManager.default.removeItem(at: file)
                }
            }
        }
        notifyChange()
    }

    public func pruneUnpinned(maxCount: Int) {
        queue.sync {
            pruneUnpinnedLocked(maxCount: maxCount)
        }
        notifyChange()
    }

    public func count(pinnedOnly: Bool? = nil) -> Int {
        queue.sync {
            let sql: String
            switch pinnedOnly {
            case .some(true):
                sql = "SELECT COUNT(*) FROM clips WHERE is_pinned = 1;"
            case .some(false):
                sql = "SELECT COUNT(*) FROM clips WHERE is_pinned = 0;"
            case .none:
                sql = "SELECT COUNT(*) FROM clips;"
            }
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return 0 }
            defer { sqlite3_finalize(stmt) }
            if sqlite3_step(stmt) == SQLITE_ROW {
                return Int(sqlite3_column_int(stmt, 0))
            }
            return 0
        }
    }

    // MARK: - Private SQLite Helpers

    private func prepareDirectories() {
        let fm = FileManager.default
        try? fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
    }

    private func openDatabase() {
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(databaseURL.path, &db, flags, nil) != SQLITE_OK {
            let message = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown SQLite error"
            NSLog("MonoPaste StorageEngine failed to open database: %@", message)
        }
    }

    private func createSchema() {
        queue.sync {
            executeSimpleSQL("PRAGMA journal_mode=WAL;")
            executeSimpleSQL("PRAGMA synchronous=NORMAL;")
            executeSimpleSQL("PRAGMA busy_timeout=5000;")
            executeSimpleSQL("""
            CREATE TABLE IF NOT EXISTS clips (
                id TEXT PRIMARY KEY,
                content_hash TEXT NOT NULL,
                kind TEXT NOT NULL,
                plain_text TEXT,
                image_filename TEXT,
                source_bundle_id TEXT,
                source_app_name TEXT,
                is_pinned INTEGER NOT NULL DEFAULT 0,
                char_count INTEGER NOT NULL DEFAULT 0,
                created_at REAL NOT NULL,
                last_used_at REAL NOT NULL
            );
            """)
            executeSimpleSQL("CREATE INDEX IF NOT EXISTS idx_clips_order ON clips(is_pinned DESC, last_used_at DESC);")
            executeSimpleSQL("CREATE INDEX IF NOT EXISTS idx_clips_last_used ON clips(last_used_at DESC);")
            executeSimpleSQL("CREATE INDEX IF NOT EXISTS idx_clips_hash ON clips(content_hash);")
        }
    }

    @discardableResult
    private func executeSimpleSQL(_ sql: String) -> Bool {
        var errorMsg: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(db, sql, nil, nil, &errorMsg)
        if rc != SQLITE_OK {
            if let errorMsg {
                NSLog("MonoPaste SQLite error: %s", errorMsg)
                sqlite3_free(errorMsg)
            }
            return false
        }
        return true
    }

    private func insertClipLocked(_ item: ClipItem) -> Bool {
        let sql = """
        INSERT INTO clips (
            id, content_hash, kind, plain_text, image_filename,
            source_bundle_id, source_app_name, is_pinned, char_count,
            created_at, last_used_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, item.id.uuidString, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(stmt, 2, item.contentHash, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(stmt, 3, item.kind.rawValue, -1, SQLITE_TRANSIENT)
        bindOptionalText(stmt, index: 4, value: item.plainText)
        bindOptionalText(stmt, index: 5, value: item.imageFilename)
        bindOptionalText(stmt, index: 6, value: item.sourceBundleID)
        bindOptionalText(stmt, index: 7, value: item.sourceAppName)
        sqlite3_bind_int(stmt, 8, item.isPinned ? 1 : 0)
        sqlite3_bind_int(stmt, 9, Int32(item.charCount))
        sqlite3_bind_double(stmt, 10, item.createdAt.timeIntervalSince1970)
        sqlite3_bind_double(stmt, 11, item.lastUsedAt.timeIntervalSince1970)

        return sqlite3_step(stmt) == SQLITE_DONE
    }

    private func fetchLatestClipLocked() -> ClipItem? {
        let sql = """
        SELECT id, content_hash, kind, plain_text, image_filename, source_bundle_id, source_app_name,
               is_pinned, char_count, created_at, last_used_at
        FROM clips
        ORDER BY last_used_at DESC
        LIMIT 1;
        """
        return executeSelectLocked(sql: sql, bindings: []).first
    }

    private func fetchClipLocked(id: UUID) -> ClipItem? {
        let sql = """
        SELECT id, content_hash, kind, plain_text, image_filename, source_bundle_id, source_app_name,
               is_pinned, char_count, created_at, last_used_at
        FROM clips
        WHERE id = ?
        LIMIT 1;
        """
        return executeSelectLocked(sql: sql, bindings: [id.uuidString]).first
    }

    private func updateLastUsedLocked(id: UUID, date: Date) {
        let sql = "UPDATE clips SET last_used_at = ? WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_double(stmt, 1, date.timeIntervalSince1970)
        sqlite3_bind_text(stmt, 2, id.uuidString, -1, SQLITE_TRANSIENT)
        sqlite3_step(stmt)
    }

    private func pruneUnpinnedLocked(maxCount: Int) {
        let safeMax = max(0, maxCount)
        let selectOverflowSQL = """
        SELECT id, image_filename
        FROM clips
        WHERE is_pinned = 0
        ORDER BY last_used_at DESC
        LIMIT -1 OFFSET ?;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, selectOverflowSQL, -1, &stmt, nil) == SQLITE_OK else { return }
        sqlite3_bind_int(stmt, 1, Int32(safeMax))

        var idsToDelete: [String] = []
        var imagesToDelete: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let idPtr = sqlite3_column_text(stmt, 0) {
                idsToDelete.append(String(cString: idPtr))
            }
            if let imgPtr = sqlite3_column_text(stmt, 1) {
                imagesToDelete.append(String(cString: imgPtr))
            }
        }
        sqlite3_finalize(stmt)

        guard !idsToDelete.isEmpty else { return }

        let deleteSQL = "DELETE FROM clips WHERE id = ?;"
        var delStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, deleteSQL, -1, &delStmt, nil) == SQLITE_OK {
            for clipID in idsToDelete {
                sqlite3_reset(delStmt)
                sqlite3_bind_text(delStmt, 1, clipID, -1, SQLITE_TRANSIENT)
                sqlite3_step(delStmt)
            }
            sqlite3_finalize(delStmt)
        }

        for filename in imagesToDelete {
            deleteImageFiles(for: filename)
        }
    }

    private func fetchImageFilenamesLocked(whereClause: String) -> [String] {
        let sql = "SELECT image_filename FROM clips WHERE \(whereClause) AND image_filename IS NOT NULL;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        var results: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let ptr = sqlite3_column_text(stmt, 0) {
                results.append(String(cString: ptr))
            }
        }
        return results
    }

    private func executeSelectLocked(sql: String, bindings: [Any]) -> [ClipItem] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        for (idx, value) in bindings.enumerated() {
            let bindIndex = Int32(idx + 1)
            if let str = value as? String {
                sqlite3_bind_text(stmt, bindIndex, str, -1, SQLITE_TRANSIENT)
            } else if let intVal = value as? Int {
                sqlite3_bind_int(stmt, bindIndex, Int32(intVal))
            } else if let doubleVal = value as? Double {
                sqlite3_bind_double(stmt, bindIndex, doubleVal)
            }
        }

        var items: [ClipItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard
                let idPtr = sqlite3_column_text(stmt, 0),
                let id = UUID(uuidString: String(cString: idPtr)),
                let hashPtr = sqlite3_column_text(stmt, 1),
                let kindPtr = sqlite3_column_text(stmt, 2),
                let kind = ClipKind(rawValue: String(cString: kindPtr))
            else { continue }

            let plainText = columnOptionalText(stmt, index: 3)
            let imageFilename = columnOptionalText(stmt, index: 4)
            let sourceBundleID = columnOptionalText(stmt, index: 5)
            let sourceAppName = columnOptionalText(stmt, index: 6)
            let isPinned = sqlite3_column_int(stmt, 7) != 0
            let charCount = Int(sqlite3_column_int(stmt, 8))
            let createdAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 9))
            let lastUsedAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 10))

            items.append(ClipItem(
                id: id,
                contentHash: String(cString: hashPtr),
                kind: kind,
                plainText: plainText,
                imageFilename: imageFilename,
                sourceBundleID: sourceBundleID,
                sourceAppName: sourceAppName,
                isPinned: isPinned,
                charCount: charCount,
                createdAt: createdAt,
                lastUsedAt: lastUsedAt
            ))
        }
        return items
    }

    private func bindOptionalText(_ stmt: OpaquePointer?, index: Int32, value: String?) {
        if let value {
            sqlite3_bind_text(stmt, index, value, -1, SQLITE_TRANSIENT)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func columnOptionalText(_ stmt: OpaquePointer?, index: Int32) -> String? {
        guard let ptr = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: ptr)
    }

    private func writeImageAndThumbnail(pngData: Data, filename: String) -> Bool {
        let fullURL = fullImageURL(for: filename)
        do {
            try pngData.write(to: fullURL, options: .atomic)
        } catch {
            NSLog("MonoPaste failed to write image: %@", error.localizedDescription)
            return false
        }

        if let thumbData = Self.generatePNGThumbnail(from: pngData, maxPixelSize: 240) {
            let thumbURL = thumbnailURL(for: filename)
            try? thumbData.write(to: thumbURL, options: .atomic)
        }
        return true
    }

    private func deleteImageFiles(for filename: String) {
        try? FileManager.default.removeItem(at: fullImageURL(for: filename))
        try? FileManager.default.removeItem(at: thumbnailURL(for: filename))
    }

    private static func generatePNGThumbnail(from pngData: Data, maxPixelSize: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(pngData as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else { return nil }

        CGImageDestinationAddImage(destination, cgThumb, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return mutableData as Data
    }

    private func notifyChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .monoPasteClipsDidChange, object: self)
        }
    }
}
