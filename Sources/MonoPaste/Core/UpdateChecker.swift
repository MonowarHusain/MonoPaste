import AppKit
import Foundation
import SwiftUI

public struct GitHubReleaseAsset: Codable, Equatable, Sendable {
    public let name: String
    public let browserDownloadURL: String

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
    }
}

public struct GitHubReleaseInfo: Codable, Equatable, Sendable {
    public let tagName: String
    public let name: String
    public let body: String
    public let htmlURL: String
    public let assets: [GitHubReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case assets
    }

    public var dmgDownloadURL: URL? {
        if let dmgAsset = assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }),
           let url = URL(string: dmgAsset.browserDownloadURL) {
            return url
        }
        return URL(string: htmlURL)
    }
}

/// Native on-demand / optional-weekly semantic version checker against GitHub Releases.
/// Never transmits clipboard data or telemetry; issues a single read-only GET request when invoked.
@MainActor
public final class UpdateChecker: ObservableObject {
    public static let shared = UpdateChecker()
    public static let latestReleaseEndpoint = URL(string: "https://api.github.com/repos/MonowarHusain/MonoPaste/releases/latest")!

    @Published public private(set) var isChecking = false
    @Published public private(set) var availableRelease: GitHubReleaseInfo?
    @Published public private(set) var lastError: String?

    private var updateWindow: NSWindow?
    private let settings: AppSettings

    public init(settings: AppSettings = .shared) {
        self.settings = settings
    }

    public static var currentAppVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "2.0.0"
    }

    /// Compares semantic versions like `v2.1.0` vs `2.0.0`.
    nonisolated public static func isVersion(_ remoteRaw: String, newerThan localRaw: String) -> Bool {
        let remote = parseVersionComponents(remoteRaw)
        let local = parseVersionComponents(localRaw)
        let maxCount = max(remote.count, local.count)
        for idx in 0..<maxCount {
            let r = idx < remote.count ? remote[idx] : 0
            let l = idx < local.count ? local[idx] : 0
            if r != l {
                return r > l
            }
        }
        return false
    }

    nonisolated private static func parseVersionComponents(_ version: String) -> [Int] {
        let cleaned = version
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "^v", with: "", options: .regularExpression)
            .components(separatedBy: "-").first ?? ""
        return cleaned.split(separator: ".").compactMap { Int($0) }
    }

    public func performWeeklyCheckIfNeeded() {
        guard settings.weeklyUpdateCheckEnabled else { return }
        if let last = settings.lastUpdateCheckDate,
           Date().timeIntervalSince(last) < 7 * 24 * 60 * 60 {
            return
        }
        checkForUpdates(userInitiated: false)
    }

    public func checkForUpdates(userInitiated: Bool) {
        guard !isChecking else { return }
        isChecking = true
        lastError = nil

        var request = URLRequest(url: Self.latestReleaseEndpoint)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("MonoPaste/\(Self.currentAppVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10

        Task {
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw NSError(
                        domain: "MonoPasteUpdateChecker",
                        code: http.statusCode,
                        userInfo: [NSLocalizedDescriptionKey: "GitHub API returned status \(http.statusCode)."]
                    )
                }

                let release = try JSONDecoder().decode(GitHubReleaseInfo.self, from: data)
                settings.lastUpdateCheckDate = Date()
                isChecking = false

                if Self.isVersion(release.tagName, newerThan: Self.currentAppVersion) {
                    availableRelease = release
                    presentUpdateWindow(for: release)
                } else if userInitiated {
                    presentUpToDateAlert()
                }
            } catch {
                isChecking = false
                lastError = error.localizedDescription
                if userInitiated {
                    presentErrorAlert(message: error.localizedDescription)
                }
            }
        }
    }

    private func presentUpdateWindow(for release: GitHubReleaseInfo) {
        let view = UpdateAvailableSheetView(
            release: release,
            currentVersion: Self.currentAppVersion,
            onDownload: {
                if let url = release.dmgDownloadURL {
                    NSWorkspace.shared.open(url)
                }
                self.updateWindow?.close()
            },
            onOpenReleasePage: {
                if let url = URL(string: release.htmlURL) {
                    NSWorkspace.shared.open(url)
                }
            },
            onDismiss: {
                self.updateWindow?.close()
            }
        )

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 360),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "MonoPaste Update Available"
        window.center()
        window.contentViewController = NSHostingController(rootView: view)
        self.updateWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func presentUpToDateAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "You're up to date!"
        alert.informativeText = "MonoPaste v\(Self.currentAppVersion) is the latest release."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func presentErrorAlert(message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Unable to Check for Updates"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}

private struct UpdateAvailableSheetView: View {
    let release: GitHubReleaseInfo
    let currentVersion: String
    let onDownload: () -> Void
    let onOpenReleasePage: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(MonoTheme.accentBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(release.name.isEmpty ? "MonoPaste \(release.tagName)" : release.name)
                        .font(.system(size: 17, weight: .bold))
                    Text("Installed: v\(currentVersion) → Available: \(release.tagName)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }

            ScrollView {
                Text(release.body.isEmpty ? "A new release of MonoPaste is available on GitHub." : release.body)
                    .font(.system(size: 12.5))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack {
                Button("Release Notes", action: onOpenReleasePage)
                Spacer()
                Button("Later", action: onDismiss)
                Button("Download .dmg", action: onDownload)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 480, height: 360)
    }
}
