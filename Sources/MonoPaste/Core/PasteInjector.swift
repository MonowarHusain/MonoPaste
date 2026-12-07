import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation

public enum PasteOutcome: Equatable {
    case pasted
    case copiedOnly
    case accessibilityRequired
    case failed
}

/// Writes selected clips back to `NSPasteboard.general` and optionally injects
/// a synthetic `Cmd + V` event into the active application via CoreGraphics.
public final class PasteInjector {
    public static let shared = PasteInjector()

    private let storage: StorageEngine
    private let monitor: ClipboardMonitor
    private let settings: AppSettings

    public init(
        storage: StorageEngine = .shared,
        monitor: ClipboardMonitor = .shared,
        settings: AppSettings = .shared
    ) {
        self.storage = storage
        self.monitor = monitor
        self.settings = settings
    }

    // MARK: - Accessibility Permission

    public static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    public static func requestAccessibilityPrompt() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Paste Execution

    /// Places `item` onto the system clipboard, invokes `dismissHUD` so focus returns
    /// to the underlying app, and injects `Cmd + V` after a 60ms settle delay if allowed.
    @discardableResult
    public func paste(
        _ item: ClipItem,
        plainTextOnly: Bool = false,
        usingMonitor customMonitor: ClipboardMonitor? = nil,
        dismissHUD: () -> Void
    ) -> PasteOutcome {
        let activeMonitor = customMonitor ?? monitor
        guard writeClipToPasteboard(item, plainTextOnly: plainTextOnly, monitor: activeMonitor) else {
            dismissHUD()
            return .failed
        }

        storage.touchClip(id: item.id)

        if settings.soundFeedbackEnabled {
            NSSound(named: "Pop")?.play()
        }

        dismissHUD()

        guard settings.autoPasteEnabled else {
            return .copiedOnly
        }

        guard Self.isAccessibilityGranted else {
            return .accessibilityRequired
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            Self.sendSyntheticCommandV()
        }

        return .pasted
    }

    public func writeClipToPasteboard(
        _ item: ClipItem,
        plainTextOnly: Bool,
        monitor: ClipboardMonitor
    ) -> Bool {
        var success = false

        monitor.performInternalWrite { pasteboard in
            pasteboard.clearContents()

            if plainTextOnly {
                if let text = item.plainText, !text.isEmpty {
                    success = pasteboard.setString(text, forType: .string)
                } else if let filename = item.imageFilename,
                          let pngData = storage.loadFullImageData(for: filename) {
                    success = pasteboard.setData(pngData, forType: .png)
                }
                return
            }

            switch item.kind {
            case .text, .code, .color:
                if let text = item.plainText {
                    success = pasteboard.setString(text, forType: .string)
                }

            case .link:
                if let text = item.plainText {
                    success = pasteboard.setString(text, forType: .string)
                    if let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                        pasteboard.setString(url.absoluteString, forType: .URL)
                    }
                }

            case .file:
                if let text = item.plainText {
                    let urls = text
                        .split(separator: "\n")
                        .map { NSURL(fileURLWithPath: String($0)) }
                    if !urls.isEmpty {
                        success = pasteboard.writeObjects(urls)
                    } else {
                        success = pasteboard.setString(text, forType: .string)
                    }
                }

            case .image:
                if let filename = item.imageFilename,
                   let pngData = storage.loadFullImageData(for: filename) {
                    pasteboard.declareTypes([.png, .tiff], owner: nil)
                    let pngOK = pasteboard.setData(pngData, forType: .png)
                    if let rep = NSBitmapImageRep(data: pngData),
                       let tiffData = rep.tiffRepresentation {
                        pasteboard.setData(tiffData, forType: .tiff)
                    }
                    success = pngOK
                }
            }
        }

        return success
    }

    // MARK: - Synthetic CGEvent

    public static func sendSyntheticCommandV() {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        let vKeyCode = CGKeyCode(kVK_ANSI_V)

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false) else {
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}

