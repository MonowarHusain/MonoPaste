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

    public static let allowedHistoryLimits: [Int] = [50, 100, 200, 500]

    private enum Keys {
        static let maxHistorySize = "maxHistorySize"
        static let autoPasteEnabled = "autoPasteEnabled"
        static let soundFeedbackEnabled = "soundFeedbackEnabled"
        static let filterConcealedTypes = "filterConcealedTypes"
        static let ignoredBundleIDs = "ignoredBundleIDs"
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
}
