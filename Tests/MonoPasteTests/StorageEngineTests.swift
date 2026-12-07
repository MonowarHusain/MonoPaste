import AppKit
import CoreGraphics
import Foundation
import ImageIO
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

    @Test("Save, fetch, filter, and search clips")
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

            #expect(textClip != nil)
            #expect(linkClip != nil)
            #expect(storage.count() == 2)
            #expect(storage.fetchClips(filter: .all).count == 2)
            #expect(storage.fetchClips(filter: .text).count == 1)
            #expect(storage.fetchClips(filter: .links).count == 1)
            #expect(storage.fetchClips(filter: .all, searchQuery: "imono").first?.id == linkClip?.id)
            #expect(storage.fetchClips(filter: .all, searchQuery: "Xcode").first?.id == textClip?.id)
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
