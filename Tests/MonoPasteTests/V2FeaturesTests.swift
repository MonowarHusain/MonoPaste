import AppKit
import CoreGraphics
import Foundation
import Testing
@testable import MonoPaste

@Suite("MonoPaste v2.0.0 Features Tests")
struct V2FeaturesTests {
    @Test("ContentClassifier detects hex, rgb, and hsl colors")
    func colorDetection() {
        let hex6 = ContentClassifier.classify("#007aff")
        #expect(hex6.kind == .color)
        #expect(hex6.colorHex == "#007AFF")

        let hex3 = ContentClassifier.classify("#abc")
        #expect(hex3.kind == .color)
        #expect(hex3.colorHex == "#AABBCC")

        let rgb = ContentClassifier.classify("rgb(16, 185, 129)")
        #expect(rgb.kind == .color)
        #expect(rgb.colorHex == "#10B981")

        let hsl = ContentClassifier.classify("hsl(211, 100%, 50%)")
        #expect(hsl.kind == .color)
        #expect(hsl.colorHex == "#007BFF")
    }

    @Test("ContentClassifier detects JSON, SQL, Shell, and Swift code")
    func codeDetection() {
        let json = ContentClassifier.classify("{\"app\":\"MonoPaste\",\"version\":2}")
        #expect(json.kind == .code)
        #expect(json.languageHint == "JSON")

        let sql = ContentClassifier.classify("SELECT id, plain_text FROM clips WHERE is_pinned = 1;")
        #expect(sql.kind == .code)
        #expect(sql.languageHint == "SQL")

        let shell = ContentClassifier.classify("git commit -m \"feat: release v2.0.0\"")
        #expect(shell.kind == .code)
        #expect(shell.languageHint == "Shell")

        let swiftCode = ContentClassifier.classify("import Foundation\nfunc greet() { guard let x = Optional(1) else { return } }")
        #expect(swiftCode.kind == .code)
        #expect(swiftCode.languageHint == "Swift")
    }

    @Test("QuickActionsEngine formats JSON, cleans tracking URLs, and converts text case")
    func quickActionsTransformations() throws {
        let pretty = try #require(QuickActionsEngine.prettyPrintJSON("{\"b\":2,\"a\":1}"))
        #expect(pretty.contains("\n"))
        #expect(pretty.contains("\"a\" : 1"))

        let cleanedURL = QuickActionsEngine.stripTrackingParameters(
            from: "https://imono.pro.bd/blog?utm_source=twitter&fbclid=xyz&page=2&si=abc"
        )
        #expect(cleanedURL == "https://imono.pro.bd/blog?page=2")

        let onlyTracking = QuickActionsEngine.stripTrackingParameters(
            from: "https://imono.pro.bd/?utm_medium=social&gclid=999"
        )
        #expect(onlyTracking == "https://imono.pro.bd/")

        #expect(QuickActionsEngine.convertCase("hello world", to: .uppercase) == "HELLO WORLD")
        #expect(QuickActionsEngine.convertCase("HELLO WORLD", to: .lowercase) == "hello world")
        #expect(QuickActionsEngine.convertCase("hello_world_test", to: .camelCase) == "helloWorldTest")
        #expect(QuickActionsEngine.convertCase("helloWorldTest", to: .snakeCase) == "hello_world_test")
        #expect(QuickActionsEngine.convertCase("monopaste flagship edition", to: .titleCase) == "Monopaste Flagship Edition")
    }

    @Test("Apple Vision OCREngine recognizes rendered text from CGImage")
    func visionOCRRecognizesText() throws {
        let cgImage = try renderTextImage(text: "INVOICE 4092", width: 640, height: 180)
        let recognized = OCREngine.recognizeTextSync(in: cgImage)
        let text = try #require(recognized)
        #expect(text.uppercased().contains("INVOICE"))
        #expect(text.contains("4092"))
    }

    @Test("PasteStackManager enqueues and pops clips in strict FIFO order")
    func pasteStackFIFOOrdering() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MonoPasteStackTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let suiteName = "com.imono.monopaste.stacktests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        settings.autoPasteEnabled = false // copy-only mode avoids Accessibility requirement in tests
        let storage = StorageEngine(baseDirectory: tempDir)
        let pb = NSPasteboard(name: NSPasteboard.Name("MonoPasteStackPB-\(UUID().uuidString)"))
        let monitor = ClipboardMonitor(pasteboard: pb, storage: storage, settings: settings)
        let injector = PasteInjector(storage: storage, monitor: monitor, settings: settings)

        let stack = PasteStackManager()
        stack.startStackMode()
        #expect(stack.isStackModeActive == true)

        let c1 = ClipItem(contentHash: "h1", kind: .text, plainText: "First")
        let c2 = ClipItem(contentHash: "h2", kind: .text, plainText: "Second")
        let c3 = ClipItem(contentHash: "h3", kind: .text, plainText: "Third")

        stack.enqueue(c1)
        stack.enqueue(c2)
        stack.enqueue(c3)

        #expect(stack.queuePosition(for: c1.id) == 1)
        #expect(stack.queuePosition(for: c2.id) == 2)
        #expect(stack.queuePosition(for: c3.id) == 3)

        let firstPopped = stack.pasteNext(injector: injector, monitor: monitor)
        #expect(firstPopped?.id == c1.id)
        #expect(pb.string(forType: .string) == "First")
        #expect(stack.isStackModeActive == true)

        let secondPopped = stack.pasteNext(injector: injector, monitor: monitor)
        #expect(secondPopped?.id == c2.id)
        #expect(pb.string(forType: .string) == "Second")

        let thirdPopped = stack.pasteNext(injector: injector, monitor: monitor)
        #expect(thirdPopped?.id == c3.id)
        #expect(pb.string(forType: .string) == "Third")
        #expect(stack.queue.isEmpty)
        #expect(stack.isStackModeActive == false)
    }

    @Test("UpdateChecker compares semantic versions accurately")
    func semanticVersionComparison() {
        #expect(UpdateChecker.isVersion("v2.1.0", newerThan: "2.0.0") == true)
        #expect(UpdateChecker.isVersion("2.0.1", newerThan: "2.0.0") == true)
        #expect(UpdateChecker.isVersion("v2.0.0", newerThan: "2.0.0") == false)
        #expect(UpdateChecker.isVersion("1.9.9", newerThan: "2.0.0") == false)
    }

    private func renderTextImage(text: String, width: Int, height: Int) throws -> CGImage {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: width * 4,
            bitsPerPixel: 32
        ))

        NSGraphicsContext.saveGraphicsState()
        let ctx = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.current = ctx

        NSColor.white.setFill()
        NSBezierPath.fill(NSRect(x: 0, y: 0, width: width, height: height))

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 64),
            .foregroundColor: NSColor.black
        ]
        (text as NSString).draw(at: NSPoint(x: 40, y: 50), withAttributes: attrs)

        NSGraphicsContext.restoreGraphicsState()
        return try #require(rep.cgImage)
    }
}
