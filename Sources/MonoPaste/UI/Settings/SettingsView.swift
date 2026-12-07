import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

public enum SettingsTab: Hashable {
    case general
    case boards
    case privacy
    case about
}

@MainActor
public final class SettingsViewModel: ObservableObject {
    @Published public var selectedTab: SettingsTab
    @Published public var newBundleID: String = ""
    @Published public var newBoardName: String = ""
    @Published public var backupPassword: String = ""
    @Published public var backupStatusMessage: String?
    @Published public var showWipeConfirmation: Bool = false
    @Published public var isAccessibilityGranted: Bool = PasteInjector.isAccessibilityGranted

    public let settings: AppSettings

    public init(settings: AppSettings = .shared, initialTab: SettingsTab = .general) {
        self.settings = settings
        self.selectedTab = initialTab
    }

    public func refreshAccessibility() {
        isAccessibilityGranted = PasteInjector.isAccessibilityGranted
    }

    public func exportBackup(pinnedOnly: Bool) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType.json]
        panel.nameFieldStringValue = pinnedOnly ? "MonoPaste-Pinned-Backup.json" : "MonoPaste-Backup.json"
        panel.title = "Export MonoPaste Backup"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        let password = backupPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = StorageEngine.shared.exportBackup(
            pinnedOnly: pinnedOnly,
            encryptionPassword: password.isEmpty ? nil : password
        ) else {
            backupStatusMessage = "Failed to encode backup."
            return
        }
        do {
            try data.write(to: url, options: .atomic)
            backupStatusMessage = password.isEmpty
                ? "Exported JSON backup to \(url.lastPathComponent)."
                : "Exported AES-GCM encrypted backup to \(url.lastPathComponent)."
        } catch {
            backupStatusMessage = "Export error: \(error.localizedDescription)"
        }
    }

    public func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.json]
        panel.allowsMultipleSelection = false
        panel.title = "Restore MonoPaste Backup"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let password = backupPassword.trimmingCharacters(in: .whitespacesAndNewlines)
            let count = try StorageEngine.shared.importBackup(
                data: data,
                decryptionPassword: password.isEmpty ? nil : password
            )
            backupStatusMessage = "Restored \(count) items into local SQLite database."
        } catch {
            backupStatusMessage = "Restore failed: \(error.localizedDescription)"
        }
    }
}

public struct SettingsView: View {
    @ObservedObject private var settings: AppSettings
    @ObservedObject private var viewModel: SettingsViewModel

    public init(
        settings: AppSettings = .shared,
        viewModel: SettingsViewModel? = nil,
        initialTab: SettingsTab = .general
    ) {
        self.settings = settings
        self.viewModel = viewModel ?? SettingsViewModel(settings: settings, initialTab: initialTab)
    }

    public var body: some View {
        TabView(selection: $viewModel.selectedTab) {
            generalTab
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }
                .tag(SettingsTab.general)

            boardsAndBackupTab
                .tabItem {
                    Label("Boards & Backup", systemImage: "square.grid.2x2")
                }
                .tag(SettingsTab.boards)

            privacyTab
                .tabItem {
                    Label("Privacy & Exclusions", systemImage: "lock.shield")
                }
                .tag(SettingsTab.privacy)

            aboutTab
                .tabItem {
                    Label("About & Open Source", systemImage: "info.circle")
                }
                .tag(SettingsTab.about)
        }
        .padding(18)
        .frame(width: 580, height: 455)
        .onAppear {
            viewModel.refreshAccessibility()
        }
    }

    // MARK: - General Tab

    private var generalTab: some View {
        Form {
            Section {
                Toggle("Launch MonoPaste at Login", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.setLaunchAtLogin($0) }
                ))

                Picker("Max Unpinned History", selection: $settings.maxHistorySize) {
                    ForEach(AppSettings.allowedHistoryLimits, id: \.self) { limit in
                        Text("\(limit) items").tag(limit)
                    }
                }
                .onChange(of: settings.maxHistorySize) { newLimit in
                    StorageEngine.shared.pruneUnpinned(maxCount: newLimit)
                }

                Picker("Paste Behavior", selection: $settings.autoPasteEnabled) {
                    Text("Auto-paste into active app (⌘V)").tag(true)
                    Text("Copy to clipboard only").tag(false)
                }

                Toggle("Subtle sound cues on capture, pin, and paste", isOn: $settings.soundFeedbackEnabled)
            } header: {
                Text("Behavior & History")
            }

            Section {
                Toggle("Check GitHub Releases weekly for updates", isOn: $settings.weeklyUpdateCheckEnabled)

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(viewModel.isAccessibilityGranted ? Color.green : Color.orange)
                                .frame(width: 8, height: 8)
                            Text(viewModel.isAccessibilityGranted ? "Accessibility Granted" : "Accessibility Required for Auto-Paste")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        Text("Required only to send synthetic ⌘V after selecting a clip. Global ⌥V shortcut works without it.")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button(viewModel.isAccessibilityGranted ? "Open Settings" : "Grant Access") {
                        if !viewModel.isAccessibilityGranted {
                            _ = PasteInjector.requestAccessibilityPrompt()
                        }
                        PasteInjector.openAccessibilitySettings()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            viewModel.refreshAccessibility()
                        }
                    }
                }
            } header: {
                Text("Permissions & Updates")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Boards & Backup Tab

    private var boardsAndBackupTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Custom Pin Boards")
                    .font(.system(size: 13, weight: .semibold))

                List {
                    ForEach(settings.pinBoards, id: \.self) { board in
                        HStack {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 11))
                                .foregroundColor(MonoTheme.accentBlue)
                            Text(board)
                                .font(.system(size: 12.5, weight: .medium))
                            Spacer()
                            if board == "General" {
                                Text("Default")
                                    .font(.system(size: 10.5))
                                    .foregroundColor(.secondary)
                            } else {
                                Button {
                                    settings.removePinBoard(board)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .frame(height: 130)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                )

                HStack(spacing: 8) {
                    TextField("New Pin Board (e.g. Design, Snippets)", text: $viewModel.newBoardName)
                        .textFieldStyle(.roundedBorder)
                    Button("Add Board") {
                        settings.addPinBoard(viewModel.newBoardName)
                        viewModel.newBoardName = ""
                    }
                    .disabled(viewModel.newBoardName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("JSON / AES-GCM Encrypted Backup & Restore")
                    .font(.system(size: 13, weight: .semibold))

                SecureField("Optional password (leave blank for plain JSON)", text: $viewModel.backupPassword)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: 10) {
                    Button("Export Pinned Boards…") {
                        viewModel.exportBackup(pinnedOnly: true)
                    }
                    Button("Export Full History…") {
                        viewModel.exportBackup(pinnedOnly: false)
                    }
                    Spacer()
                    Button("Restore from Backup…") {
                        viewModel.importBackup()
                    }
                }

                if let status = viewModel.backupStatusMessage {
                    Text(status)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(MonoTheme.accentBlue)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }

    // MARK: - Privacy Tab

    private var privacyTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $settings.filterConcealedTypes) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ignore Concealed & Transient Password Types")
                        .font(.system(size: 13, weight: .medium))
                    Text("Automatically skips org.nspasteboard.ConcealedType, TransientType, and AutoGeneratedType.")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Ignored Source Applications (Bundle IDs)")
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    Button("Restore Defaults") {
                        settings.resetIgnoredBundleIDs()
                    }
                    .font(.system(size: 11))
                }

                List {
                    ForEach(settings.ignoredBundleIDs, id: \.self) { bundleID in
                        HStack {
                            Text(bundleID)
                                .font(.system(size: 12, design: .monospaced))
                            Spacer()
                            Button {
                                settings.removeIgnoredBundleID(bundleID)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 150)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                )

                HStack(spacing: 8) {
                    TextField("e.g. com.agilebits.onepassword7", text: $viewModel.newBundleID)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                    Button("Add Bundle ID") {
                        settings.addIgnoredBundleID(viewModel.newBundleID)
                        viewModel.newBundleID = ""
                    }
                    .disabled(viewModel.newBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            Spacer()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Local Storage Path")
                        .font(.system(size: 11.5, weight: .medium))
                    Text("~/Library/Application Support/MonoPaste/monopaste.sqlite")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button(role: .destructive) {
                    viewModel.showWipeConfirmation = true
                } label: {
                    Text("Wipe All History & Images")
                }
                .confirmationDialog(
                    "Wipe all clipboard history and cached images?",
                    isPresented: $viewModel.showWipeConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Wipe Everything (Including Pinned)", role: .destructive) {
                        StorageEngine.shared.wipeAll()
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This permanently deletes the SQLite history and all saved PNG images from disk.")
                }
            }
        }
        .padding(.top, 4)
    }

    // MARK: - About Tab

    private var aboutTab: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 4)

            Image(systemName: "doc.on.clipboard.fill")
                .font(.system(size: 42, weight: .regular))
                .foregroundColor(MonoTheme.accentBlue)
                .frame(width: 72, height: 72)
                .background(MonoTheme.accentBlue.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(spacing: 4) {
                Text("MonoPaste")
                    .font(.system(size: 20, weight: .bold))
                Text("Version 2.0.0 · Flagship Apple Edition (Universal)")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Label("Zero Clipboard Telemetry · Optional GitHub Update Check Only", systemImage: "lock.shield")
                Label("SQLite3 FTS5 + On-Device Apple Vision OCR", systemImage: "internaldrive")
                Label("Open Source under the MIT License", systemImage: "checkmark.seal")
            }
            .font(.system(size: 12.5))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(spacing: 12) {
                Link("GitHub Repository", destination: URL(string: "https://github.com/MonowarHusain/MonoPaste")!)
                Text("·").foregroundColor(.secondary)
                Link("iMono (imono.pro.bd)", destination: URL(string: "https://imono.pro.bd")!)
                Text("·").foregroundColor(.secondary)
                Button("Check for Updates") {
                    UpdateChecker.shared.checkForUpdates(userInitiated: true)
                }
                .buttonStyle(.link)
            }
            .font(.system(size: 12.5, weight: .medium))

            Text("Copyright © 2026 Monowar Husain / iMono. MIT License.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            Spacer(minLength: 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
