import Combine
import Foundation

/// Manages sequential FIFO Paste Stack mode (`Option + Shift + V`).
/// Copies made while Stack Mode is active are pushed in order and pasted one-by-one.
public final class PasteStackManager: ObservableObject {
    public static let shared = PasteStackManager()

    @Published public private(set) var isStackModeActive: Bool = false
    @Published public private(set) var queue: [ClipItem] = []

    public var onStackModeChanged: ((Bool) -> Void)?

    public init() {}

    public func toggleStackMode() {
        if isStackModeActive {
            stopStackMode()
        } else {
            startStackMode()
        }
    }

    public func startStackMode() {
        isStackModeActive = true
        onStackModeChanged?(true)
    }

    public func stopStackMode() {
        isStackModeActive = false
        queue.removeAll()
        onStackModeChanged?(false)
    }

    public func clearQueue() {
        queue.removeAll()
    }

    /// Appends a newly copied clip to the FIFO queue when stack mode is active.
    public func enqueue(_ item: ClipItem) {
        let perform = {
            guard self.isStackModeActive else { return }
            if self.queue.last?.id == item.id { return }
            self.queue.append(item)
        }
        if Thread.isMainThread {
            perform()
        } else {
            DispatchQueue.main.sync(execute: perform)
        }
    }

    /// Returns 1-based queue position for HUD badges (`1, 2, 3...`), or nil if not queued.
    public func queuePosition(for clipID: UUID) -> Int? {
        guard let index = queue.firstIndex(where: { $0.id == clipID }) else { return nil }
        return index + 1
    }

    /// Pops and pastes the next queued clip in FIFO order, auto-deactivating stack mode when empty.
    @discardableResult
    public func pasteNext(
        injector: PasteInjector = .shared,
        monitor: ClipboardMonitor = .shared,
        dismissHUD: () -> Void = {}
    ) -> ClipItem? {
        guard isStackModeActive, !queue.isEmpty else { return nil }
        let next = queue.removeFirst()
        _ = injector.paste(next, plainTextOnly: false, usingMonitor: monitor, dismissHUD: dismissHUD)
        if queue.isEmpty {
            isStackModeActive = false
            onStackModeChanged?(false)
        }
        return next
    }
}
