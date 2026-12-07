import AppKit
import Combine
import SwiftUI

public enum SettingsTab: Hashable {
    case general
    case privacy
    case about
}

@MainActor
public final class SettingsViewModel: ObservableObject {
    @Published public var selectedTab: SettingsTab
    @Published public var newBundleID: String = ""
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
        .frame(width: 540, height: 420)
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

                Toggle("Subtle sound feedback on paste", isOn: $settings.soundFeedbackEnabled)
            } header: {
                Text("Behavior & History")
            }

            Section {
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
                Text("Permissions")
            }
        }
        .formStyle(.grouped)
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
                Text("Version 1.0.0 · Universal macOS Binary")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Label("Zero Telemetry & Zero Network Entitlements", systemImage: "wifi.slash")
                Label("100% Local WAL-Mode SQLite3 & On-Disk Images", systemImage: "internaldrive")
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
