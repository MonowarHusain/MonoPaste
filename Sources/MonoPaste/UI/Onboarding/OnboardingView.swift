import AppKit
import Combine
import SwiftUI

@MainActor
public final class OnboardingViewModel: ObservableObject {
    @Published public var currentStep: Int = 0
    @Published public var isAccessibilityGranted: Bool = PasteInjector.isAccessibilityGranted
    @Published public var sandboxText: String = ""
    @Published public var sampleCopiedNotice: Bool = false

    private var pollTimer: Timer?
    public var onFinish: (() -> Void)?

    public init() {}

    public func startPollingAccessibility() {
        stopPollingAccessibility()
        isAccessibilityGranted = PasteInjector.isAccessibilityGranted
        let timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isAccessibilityGranted = PasteInjector.isAccessibilityGranted
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    public func stopPollingAccessibility() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    public func requestAccessibility() {
        _ = PasteInjector.requestAccessibilityPrompt()
        PasteInjector.openAccessibilitySettings()
    }

    public func copySampleSnippet() {
        let sample = "MonoPaste v2.0.0 — Native macOS Clipboard History"
        ClipboardMonitor.shared.performInternalWrite { pb in
            pb.clearContents()
            pb.setString(sample, forType: .string)
        }
        StorageEngine.shared.saveTextClip(
            kind: .text,
            plainText: sample,
            sourceBundleID: Bundle.main.bundleIdentifier ?? "com.imono.monopaste",
            sourceAppName: "MonoPaste"
        )
        sampleCopiedNotice = true
    }

    public func finishOnboarding() {
        AppSettings.shared.hasCompletedOnboarding = true
        stopPollingAccessibility()
        onFinish?()
    }
}

public struct OnboardingView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject public var viewModel: OnboardingViewModel

    public init(viewModel: OnboardingViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            Group {
                switch viewModel.currentStep {
                case 0:
                    welcomeStep
                case 1:
                    accessibilityStep
                default:
                    tryItNowStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(28)

            Divider()

            footerNavigation
        }
        .frame(width: 560, height: 430)
        .background(MonoTheme.elevatedCardColor(for: colorScheme))
        .onAppear {
            viewModel.startPollingAccessibility()
        }
        .onDisappear {
            viewModel.stopPollingAccessibility()
        }
    }

    // MARK: - Step 1: Welcome

    private var welcomeStep: some View {
        VStack(spacing: 18) {
            Image(systemName: "doc.on.clipboard.fill")
                .font(.system(size: 40))
                .foregroundColor(.white)
                .frame(width: 72, height: 72)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.08, green: 0.08, blue: 0.10), MonoTheme.accentBlue],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: MonoTheme.accentBlue.opacity(0.25), radius: 12, y: 6)

            VStack(spacing: 6) {
                Text("Welcome to MonoPaste 2.0")
                    .font(.system(size: 22, weight: .bold))
                Text("Fast, Local, Open-Source Clipboard History for macOS.")
                    .font(.system(size: 13.5))
                    .foregroundColor(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                featureRow(
                    icon: "command",
                    title: "Instant Floating HUD (⌥V)",
                    subtitle: "Search text, code, colors, and OCR screenshots in milliseconds via FTS5."
                )
                featureRow(
                    icon: "lock.shield",
                    title: "100% Local & Password-Manager Safe",
                    subtitle: "Zero telemetry. Automatically ignores 1Password, Bitwarden, and ConcealedType."
                )
                featureRow(
                    icon: "bolt.circle",
                    title: "Quick Actions (⌘K) & Paste Stack (⌥⇧V)",
                    subtitle: "Format JSON, strip URL tracking, copy image OCR text, or paste FIFO queues."
                )
            }
            .padding(14)
            .background(MonoTheme.secondaryFillColor(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func featureRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(MonoTheme.accentBlue)
                .frame(width: 24, height: 24)
                .background(MonoTheme.accentBlue.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Step 2: Live Accessibility Check

    private var accessibilityStep: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 4)

            Image(systemName: viewModel.isAccessibilityGranted ? "checkmark.shield.fill" : "hand.raised.circle.fill")
                .font(.system(size: 46))
                .foregroundColor(viewModel.isAccessibilityGranted ? .green : .orange)

            VStack(spacing: 6) {
                Text("Enable Instant Auto-Paste")
                    .font(.system(size: 20, weight: .bold))
                Text("MonoPaste uses macOS Accessibility solely to send synthetic ⌘V when you press Enter. Global ⌥V works without it.")
                    .font(.system(size: 12.5))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 430)
            }

            HStack(spacing: 10) {
                Circle()
                    .fill(viewModel.isAccessibilityGranted ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                Text(viewModel.isAccessibilityGranted ? "✓ Accessibility Enabled" : "Waiting for Accessibility Permission…")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundColor(viewModel.isAccessibilityGranted ? .green : .orange)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                (viewModel.isAccessibilityGranted ? Color.green : Color.orange).opacity(0.12)
            )
            .clipShape(Capsule())

            if !viewModel.isAccessibilityGranted {
                Button("Grant Accessibility Permission") {
                    viewModel.requestAccessibility()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            Spacer(minLength: 4)
        }
    }

    // MARK: - Step 3: Interactive Sandbox

    private var tryItNowStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Try MonoPaste Live")
                    .font(.system(size: 20, weight: .bold))
                Text("Click Copy Sample Snippet, focus the sandbox box below, and press Option + V (⌥V) to open the HUD and paste.")
                    .font(.system(size: 12.5))
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 10) {
                Button("Copy Sample Snippet") {
                    viewModel.copySampleSnippet()
                }
                .buttonStyle(.borderedProminent)

                if viewModel.sampleCopiedNotice {
                    Label("Added to MonoPaste — now press ⌥V!", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.green)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Paste Sandbox")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)

                TextEditor(text: $viewModel.sandboxText)
                    .font(.system(size: 13, design: .monospaced))
                    .padding(8)
                    .frame(height: 155)
                    .background(MonoTheme.secondaryFillColor(for: colorScheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    // MARK: - Footer

    private var footerNavigation: some View {
        HStack {
            Button("Skip") {
                viewModel.finishOnboarding()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5))
            .foregroundColor(.secondary)

            Spacer()

            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { idx in
                    Circle()
                        .fill(idx == viewModel.currentStep ? MonoTheme.accentBlue : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                }
            }

            Spacer()

            HStack(spacing: 8) {
                if viewModel.currentStep > 0 {
                    Button("Back") {
                        viewModel.currentStep -= 1
                    }
                }

                if viewModel.currentStep < 2 {
                    Button("Continue") {
                        viewModel.currentStep += 1
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button("Get Started") {
                        viewModel.finishOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}
