import Combine
import Foundation
import ServiceManagement

/// User-configurable preferences backed by `UserDefaults`.
public final class AppSettings: ObservableObject {
    public static let shared = AppSettings()

    public static let defaultIgnoredBundleIDs: [String] = [
        "com.1password.1password",
        "com.bitwarden.desktop",
        "com.apple.keychainaccess",
        "org.keepassxc.keepassxc"
    ]

    public static let defaultPinBoards: [String] = [
        "General",
        "Code",
        "Prompts",
        "Links"
    ]

    public static let allowedHistoryLimits: [Int] = [50, 100, 200, 500]

    private enum Keys {
        static let maxHistorySize = "maxHistorySize"
        static let autoPasteEnabled = "autoPasteEnabled"
        static let soundFeedbackEnabled = "soundFeedbackEnabled"
        static let filterConcealedTypes = "filterConcealedTypes"
        static let ignoredBundleIDs = "ignoredBundleIDs"
        static let pinBoards = "pinBoards"
        static let hasCompletedOnboarding = "hasCompletedOnboarding"
        static let weeklyUpdateCheckEnabled = "weeklyUpdateCheckEnabled"
        static let lastUpdateCheckTimestamp = "lastUpdateCheckTimestamp"
    }

    private let defaults: UserDefaults

    @Published public var maxHistorySize: Int {
        didSet {
            defaults.set(maxHistorySize, forKey: Keys.maxHistorySize)
        }
    }

    @Published public var autoPasteEnabled: Bool {
        didSet {
            defaults.set(autoPasteEnabled, forKey: Keys.autoPasteEnabled)
        }
    }

    @Published public var soundFeedbackEnabled: Bool {
        didSet {
            defaults.set(soundFeedbackEnabled, forKey: Keys.soundFeedbackEnabled)
        }
    }

    @Published public var filterConcealedTypes: Bool {
        didSet {
            defaults.set(filterConcealedTypes, forKey: Keys.filterConcealedTypes)
        }
    }

    @Published public var ignoredBundleIDs: [String] {
        didSet {
            defaults.set(ignoredBundleIDs, forKey: Keys.ignoredBundleIDs)
        }
    }

    @Published public var pinBoards: [String] {
        didSet {
            defaults.set(pinBoards, forKey: Keys.pinBoards)
        }
    }

    @Published public var hasCompletedOnboarding: Bool {
        didSet {
            defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding)
        }
    }

    @Published public var weeklyUpdateCheckEnabled: Bool {
        didSet {
            defaults.set(weeklyUpdateCheckEnabled, forKey: Keys.weeklyUpdateCheckEnabled)
        }
    }

    @Published public var launchAtLogin: Bool = false

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedLimit = defaults.integer(forKey: Keys.maxHistorySize)
        self.maxHistorySize = storedLimit > 0 ? storedLimit : 200

        if defaults.object(forKey: Keys.autoPasteEnabled) != nil {
            self.autoPasteEnabled = defaults.bool(forKey: Keys.autoPasteEnabled)
        } else {
            self.autoPasteEnabled = true
        }

        self.soundFeedbackEnabled = defaults.bool(forKey: Keys.soundFeedbackEnabled)

        if defaults.object(forKey: Keys.filterConcealedTypes) != nil {
            self.filterConcealedTypes = defaults.bool(forKey: Keys.filterConcealedTypes)
        } else {
            self.filterConcealedTypes = true
        }

        if let storedBundles = defaults.stringArray(forKey: Keys.ignoredBundleIDs) {
            self.ignoredBundleIDs = storedBundles
        } else {
            self.ignoredBundleIDs = Self.defaultIgnoredBundleIDs
        }

        if let storedBoards = defaults.stringArray(forKey: Keys.pinBoards), !storedBoards.isEmpty {
            self.pinBoards = storedBoards
        } else {
            self.pinBoards = Self.defaultPinBoards
        }

        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)

        if defaults.object(forKey: Keys.weeklyUpdateCheckEnabled) != nil {
            self.weeklyUpdateCheckEnabled = defaults.bool(forKey: Keys.weeklyUpdateCheckEnabled)
        } else {
            self.weeklyUpdateCheckEnabled = true
        }

        if #available(macOS 13.0, *) {
            self.launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        guard #available(macOS 13.0, *) else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            NSLog("MonoPaste SMAppService error: %@", error.localizedDescription)
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    public func addIgnoredBundleID(_ bundleID: String) {
        let trimmed = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !ignoredBundleIDs.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            ignoredBundleIDs.append(trimmed)
        }
    }

    public func removeIgnoredBundleID(_ bundleID: String) {
        ignoredBundleIDs.removeAll { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    public func resetIgnoredBundleIDs() {
        ignoredBundleIDs = Self.defaultIgnoredBundleIDs
    }

    // MARK: - Pin Boards Management

    public func addPinBoard(_ rawName: String) {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "All Pinned" else { return }
        if !pinBoards.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            pinBoards.append(trimmed)
        }
    }

    public func renamePinBoard(from oldName: String, to rawNewName: String, storage: StorageEngine = .shared) {
        let newName = rawNewName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty, newName != "All Pinned", oldName != "General" else { return }
        guard let index = pinBoards.firstIndex(of: oldName) else { return }
        guard !pinBoards.contains(where: { $0.caseInsensitiveCompare(newName) == .orderedSame }) else { return }
        pinBoards[index] = newName
        storage.renameBoard(from: oldName, to: newName)
    }

    public func removePinBoard(_ name: String, storage: StorageEngine = .shared) {
        guard name != "General" else { return }
        storage.renameBoard(from: name, to: "General")
        pinBoards.removeAll { $0 == name }
    }

    public var lastUpdateCheckDate: Date? {
        get {
            let ts = defaults.double(forKey: Keys.lastUpdateCheckTimestamp)
            return ts > 0 ? Date(timeIntervalSince1970: ts) : nil
        }
        set {
            defaults.set(newValue?.timeIntervalSince1970 ?? 0, forKey: Keys.lastUpdateCheckTimestamp)
        }
    }
}
