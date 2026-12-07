import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SQLite3
import Testing
import UniformTypeIdentifiers
@testable import MonoPaste

@Suite("StorageEngine Tests")
struct StorageEngineTests {
    private func withTempStorage(_ body: (StorageEngine, URL) throws -> Void) throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MonoPasteTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let storage = StorageEngine(baseDirectory: tempDir)
        try body(storage, tempDir)
    }

    @Test("Save, fetch, filter, and search clips with FTS5")
    func saveFetchAndFilterClips() throws {
        try withTempStorage { storage, _ in
            let textClip = storage.saveTextClip(
                kind: .text,
                plainText: "let x = 42",
                sourceBundleID: "com.apple.dt.Xcode",
                sourceAppName: "Xcode"
            )
            let linkClip = storage.saveTextClip(
                kind: .link,
                plainText: "https://imono.pro.bd",
                sourceBundleID: "com.apple.Safari",
                sourceAppName: "Safari"
            )
            let colorClip = storage.saveTextClip(
                kind: .color,
                plainText: "#007AFF",
                sourceBundleID: "com.figma.Desktop",
                sourceAppName: "Figma",
                colorHex: "#007AFF"
            )

            #expect(textClip != nil)
            #expect(linkClip != nil)
            #expect(colorClip != nil)
            #expect(storage.count() == 3)
            #expect(storage.fetchClips(filter: .all).count == 3)
            #expect(storage.fetchClips(filter: .text).count == 1)
            #expect(storage.fetchClips(filter: .links).count == 1)
            #expect(storage.fetchClips(filter: .colors).count == 1)
            #expect(storage.fetchClips(filter: .all, searchQuery: "imono").first?.id == linkClip?.id)
            #expect(storage.fetchClips(filter: .all, searchQuery: "Xcode").first?.id == textClip?.id)
            #expect(storage.fetchClips(filter: .all, searchQuery: "#007").first?.id == colorClip?.id)
        }
    }

    @Test("FTS5 indexes OCR text for instant screenshot search")
    func fts5IndexesOCRText() throws {
        try withTempStorage { storage, _ in
            let pngData = try makeSolidPNGData(width: 200, height: 200)
            let clip = try #require(storage.saveImageClip(
                pngData: pngData,
                pixelWidth: 200,
                pixelHeight: 200,
                sourceBundleID: "com.apple.screencaptureui",
                sourceAppName: "Screenshot"
            ))

            storage.updateOCRText(id: clip.id, ocrText: "Invoice #4092 Total $1,250.00")

            let results = storage.fetchClips(filter: .images, searchQuery: "invoi")
            #expect(results.count == 1)
            #expect(results.first?.id == clip.id)
            #expect(results.first?.ocrText?.contains("4092") == true)
        }
    }

    @Test("Automatic v1 -> v2 SQLite migration preserves rows and backfills FTS5")
    func v1ToV2SchemaMigration() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MonoPasteMigration-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let dbURL = tempDir.appendingPathComponent("monopaste.sqlite")
        var db: OpaquePointer?
        #expect(sqlite3_open(dbURL.path, &db) == SQLITE_OK)

        let v1SQL = """
        CREATE TABLE clips (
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
        INSERT INTO clips (id, content_hash, kind, plain_text, source_bundle_id, source_app_name, is_pinned, char_count, created_at, last_used_at)
        VALUES ('\(UUID().uuidString)', 'abc123', 'text', 'Legacy v1 clip payload', 'com.apple.Notes', 'Notes', 1, 22, 1700000000, 1700000000);
        PRAGMA user_version = 1;
        """
        #expect(sqlite3_exec(db, v1SQL, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db)

        // Open via v2 StorageEngine -> should migrate cleanly and index legacy row in FTS5
        let storage = StorageEngine(baseDirectory: tempDir)
        #expect(storage.count() == 1)
        let migrated = storage.fetchClips(filter: .all, searchQuery: "Legacy")
        #expect(migrated.count == 1)
        #expect(migrated.first?.boardName == "General")
        #expect(migrated.first?.isPinned == true)
    }

    @Test("Pin Boards and Encrypted JSON Backup/Restore round-trip")
    func pinBoardsAndEncryptedBackupRoundTrip() throws {
        try withTempStorage { sourceStorage, _ in
            let clip = try #require(sourceStorage.saveTextClip(
                kind: .code,
                plainText: "SELECT * FROM clips;",
                sourceBundleID: "com.apple.Terminal",
                sourceAppName: "Terminal",
                languageHint: "SQL"
            ))
            sourceStorage.assignBoard(id: clip.id, boardName: "Code", autoPin: true)

            let codeBoardClips = sourceStorage.fetchClips(filter: .pinned, boardName: "Code")
            #expect(codeBoardClips.count == 1)
            #expect(codeBoardClips.first?.boardName == "Code")

            let encrypted = try #require(sourceStorage.exportBackup(pinnedOnly: true, encryptionPassword: "secret-pass"))

            try withTempStorage { targetStorage, _ in
                let imported = try targetStorage.importBackup(data: encrypted, decryptionPassword: "secret-pass")
                #expect(imported == 1)
                let restored = targetStorage.fetchClips(filter: .pinned, boardName: "Code")
                #expect(restored.first?.plainText == "SELECT * FROM clips;")
                #expect(restored.first?.languageHint == "SQL")
            }
        }
    }

    @Test("Smart deduplication updates timestamp instead of duplicating latest clip")
    func smartDeduplicationUpdatesTimestamp() throws {
        try withTempStorage { storage, _ in
            let first = try #require(storage.saveTextClip(
                kind: .text,
                plainText: "duplicate-payload",
                sourceBundleID: "com.apple.Terminal",
                sourceAppName: "Terminal"
            ))
            Thread.sleep(forTimeInterval: 0.02)

            let second = try #require(storage.saveTextClip(
                kind: .text,
                plainText: "duplicate-payload",
                sourceBundleID: "com.apple.Terminal",
                sourceAppName: "Terminal"
            ))

            #expect(storage.count() == 1)
            #expect(first.id == second.id)
            #expect(second.lastUsedAt.timeIntervalSince1970 > first.lastUsedAt.timeIntervalSince1970)
        }
    }

    @Test("SHA-256 hashing is deterministic")
    func sha256HashingIsDeterministic() {
        let hashA = StorageEngine.sha256Hex(of: "MonoPaste")
        let hashB = StorageEngine.sha256Hex(of: "MonoPaste")
        let hashC = StorageEngine.sha256Hex(of: "monopaste")
        #expect(hashA == hashB)
        #expect(hashA.count == 64)
        #expect(hashA != hashC)
    }

    @Test("Pinned clips survive auto-pruning")
    func pinnedClipsSurviveAutoPruning() throws {
        try withTempStorage { storage, _ in
            let pinned = try #require(storage.saveTextClip(
                kind: .text,
                plainText: "Pinned snippet",
                sourceBundleID: "com.apple.Notes",
                sourceAppName: "Notes",
                maxUnpinnedCount: 5
            ))
            storage.togglePin(id: pinned.id)

            for i in 1...8 {
                Thread.sleep(forTimeInterval: 0.005)
                storage.saveTextClip(
                    kind: .text,
                    plainText: "Unpinned item \(i)",
                    sourceBundleID: "com.apple.TextEdit",
                    sourceAppName: "TextEdit",
                    maxUnpinnedCount: 4
                )
            }

            #expect(storage.count(pinnedOnly: true) == 1)
            #expect(storage.count(pinnedOnly: false) == 4)
            #expect(storage.count() == 5)
            #expect(storage.fetchClips(filter: .pinned).first?.id == pinned.id)
        }
    }

    @Test("Image persistence generates thumbnail and deletes orphaned files")
    func imageStorageAndOrphanCleanup() throws {
        try withTempStorage { storage, _ in
            let pngData = try makeSolidPNGData(width: 400, height: 400)
            let clip = try #require(storage.saveImageClip(
                pngData: pngData,
                pixelWidth: 400,
                pixelHeight: 400,
                sourceBundleID: "com.apple.Preview",
                sourceAppName: "Preview"
            ))
            let filename = try #require(clip.imageFilename)
            let fullURL = storage.fullImageURL(for: filename)
            let thumbURL = storage.thumbnailURL(for: filename)

            #expect(FileManager.default.fileExists(atPath: fullURL.path))
            #expect(FileManager.default.fileExists(atPath: thumbURL.path))

            storage.deleteClip(id: clip.id)
            #expect(storage.count() == 0)
            #expect(!FileManager.default.fileExists(atPath: fullURL.path))
            #expect(!FileManager.default.fileExists(atPath: thumbURL.path))
        }
    }

    private func makeSolidPNGData(width: Int, height: Int) throws -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw NSError(domain: "MonoPasteTests", code: 1)
        }
        ctx.setFillColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        guard let cgImage = ctx.makeImage() else {
            throw NSError(domain: "MonoPasteTests", code: 2)
        }

        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(domain: "MonoPasteTests", code: 3)
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "MonoPasteTests", code: 4)
        }
        return mutableData as Data
    }
}
