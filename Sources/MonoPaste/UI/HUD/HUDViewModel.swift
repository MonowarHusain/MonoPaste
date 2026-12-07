import AppKit
import Combine
import Foundation

/// Observable state and keyboard-driven actions for the floating HUD.
@MainActor
public final class HUDViewModel: ObservableObject {
    @Published public var clips: [ClipItem] = []
    @Published public var selectedClipID: UUID?
    @Published public var searchQuery: String = "" {
        didSet {
            reloadClips()
        }
    }
    @Published public var activeFilter: ClipFilter = .all {
        didSet {
            if activeFilter != .pinned {
                selectedPinBoard = "All Pinned"
            }
            reloadClips()
        }
    }
    @Published public var selectedPinBoard: String = "All Pinned" {
        didSet {
            reloadClips()
        }
    }
    @Published public var isAccessibilityGranted: Bool = PasteInjector.isAccessibilityGranted
    @Published public var statusBannerMessage: String?
    @Published public var toastMessage: String?
    @Published public var isQuickLookPresented: Bool = false
    @Published public var isQuickActionsPresented: Bool = false
    @Published public var focusSearchTrigger: UUID = UUID()

    private let storage: StorageEngine
    private let injector: PasteInjector
    private let monitor: ClipboardMonitor
    private let settings: AppSettings
    public let stackManager: PasteStackManager
    private var cancellables = Set<AnyCancellable>()

    public var onDismissRequested: (() -> Void)?

    public init(
        storage: StorageEngine = .shared,
        injector: PasteInjector = .shared,
        monitor: ClipboardMonitor = .shared,
        settings: AppSettings = .shared,
        stackManager: PasteStackManager = .shared
    ) {
        self.storage = storage
        self.injector = injector
        self.monitor = monitor
        self.settings = settings
        self.stackManager = stackManager

        NotificationCenter.default.publisher(for: .monoPasteClipsDidChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.reloadClips()
            }
            .store(in: &cancellables)

        reloadClips()
    }

    public var pinBoardTabs: [String] {
        ["All Pinned"] + settings.pinBoards
    }

    public var selectedClip: ClipItem? {
        guard let selectedClipID else { return clips.first }
        return clips.first(where: { $0.id == selectedClipID }) ?? clips.first
    }

    public func prepareForDisplay() {
        isAccessibilityGranted = PasteInjector.isAccessibilityGranted
        statusBannerMessage = nil
        toastMessage = nil
        isQuickLookPresented = false
        isQuickActionsPresented = false
        searchQuery = ""
        activeFilter = .all
        selectedPinBoard = "All Pinned"
        reloadClips()
        selectedClipID = clips.first?.id
        focusSearchTrigger = UUID()
    }

    public func reloadClips() {
        let boardFilter = activeFilter == .pinned ? selectedPinBoard : nil
        let fetched = storage.fetchClips(filter: activeFilter, boardName: boardFilter, searchQuery: searchQuery)
        clips = fetched
        if let currentID = selectedClipID, fetched.contains(where: { $0.id == currentID }) {
            return
        }
        selectedClipID = fetched.first?.id
    }

    public func moveSelection(delta: Int) {
        guard !clips.isEmpty else {
            selectedClipID = nil
            return
        }
        guard let currentID = selectedClipID,
              let currentIndex = clips.firstIndex(where: { $0.id == currentID }) else {
            selectedClipID = clips.first?.id
            return
        }
        let nextIndex = max(0, min(clips.count - 1, currentIndex + delta))
        selectedClipID = clips[nextIndex].id
    }

    public func selectFilter(at index: Int) {
        let allFilters = ClipFilter.allCases
        guard index >= 0, index < allFilters.count else { return }
        activeFilter = allFilters[index]
    }

    public func cycleFilter(forward: Bool = true) {
        let allFilters = ClipFilter.allCases
        guard let currentIndex = allFilters.firstIndex(of: activeFilter) else {
            activeFilter = .all
            return
        }
        let nextIndex = forward
            ? (currentIndex + 1) % allFilters.count
            : (currentIndex - 1 + allFilters.count) % allFilters.count
        activeFilter = allFilters[nextIndex]
    }

    public func cyclePinBoard(forward: Bool = true) {
        if activeFilter != .pinned {
            activeFilter = .pinned
        }
        let tabs = pinBoardTabs
        guard let idx = tabs.firstIndex(of: selectedPinBoard) else {
            selectedPinBoard = "All Pinned"
            return
        }
        let next = forward ? (idx + 1) % tabs.count : (idx - 1 + tabs.count) % tabs.count
        selectedPinBoard = tabs[next]
    }

    public func moveSelected(toBoard board: String) {
        guard let clip = selectedClip else { return }
        storage.assignBoard(id: clip.id, boardName: board, autoPin: true)
        reloadClips()
        selectedClipID = clip.id
        showToast("Pinned to \(board)")
    }

    public func availableQuickActions() -> [QuickActionItem] {
        guard let clip = selectedClip else { return [] }
        return QuickActionsEngine.availableActions(for: clip, boards: settings.pinBoards)
    }

    public func runQuickAction(_ action: QuickActionKind) {
        guard let clip = selectedClip else { return }
        isQuickActionsPresented = false
        if let feedback = QuickActionsEngine.execute(
            action,
            on: clip,
            storage: storage,
            injector: injector,
            monitor: monitor,
            dismissHUD: { [weak self] in
                self?.onDismissRequested?()
            }
        ) {
            if case .deleteItem = action {
                reloadClips()
            } else if case .moveToPinBoard(_) = action {
                reloadClips()
                selectedClipID = clip.id
            }
            showToast(feedback)
        }
    }

    public func showToast(_ message: String) {
        toastMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            if self?.toastMessage == message {
                self?.toastMessage = nil
            }
        }
    }

    public func pasteSelected(plainTextOnly: Bool = false) {
        guard let clip = selectedClip else { return }
        paste(clip, plainTextOnly: plainTextOnly)
    }

    public func paste(_ clip: ClipItem, plainTextOnly: Bool = false) {
        let outcome = injector.paste(
            clip,
            plainTextOnly: plainTextOnly,
            usingMonitor: monitor,
            dismissHUD: { [weak self] in
                self?.onDismissRequested?()
            }
        )
        if outcome == .accessibilityRequired {
            isAccessibilityGranted = false
            statusBannerMessage = "Copied to clipboard — enable Accessibility for auto-paste."
        }
    }

    public func togglePinSelected() {
        guard let clip = selectedClip else { return }
        togglePin(clip)
    }

    public func togglePin(_ clip: ClipItem) {
        storage.togglePin(id: clip.id)
        if settings.soundFeedbackEnabled {
            NSSound(named: "Tink")?.play()
        }
        reloadClips()
        selectedClipID = clip.id
    }

    public func deleteSelected() {
        guard let clip = selectedClip else { return }
        delete(clip)
    }

    public func delete(_ clip: ClipItem) {
        let oldIndex = clips.firstIndex(where: { $0.id == clip.id })
        storage.deleteClip(id: clip.id)
        reloadClips()
        if let oldIndex, !clips.isEmpty {
            let clamped = min(oldIndex, clips.count - 1)
            selectedClipID = clips[clamped].id
        } else {
            selectedClipID = clips.first?.id
        }
    }

    public func requestAccessibility() {
        _ = PasteInjector.requestAccessibilityPrompt()
        PasteInjector.openAccessibilitySettings()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.isAccessibilityGranted = PasteInjector.isAccessibilityGranted
        }
    }

    public func refreshAccessibilityState() {
        isAccessibilityGranted = PasteInjector.isAccessibilityGranted
    }
}
