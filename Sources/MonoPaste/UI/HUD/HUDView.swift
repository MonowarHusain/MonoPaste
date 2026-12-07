import SwiftUI

/// Native macOS Utilitarian floating clipboard HUD.
public struct HUDView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject public var viewModel: HUDViewModel
    @FocusState private var isSearchFocused: Bool

    public init(viewModel: HUDViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                searchAndFilterHeader

                if !viewModel.isAccessibilityGranted || viewModel.statusBannerMessage != nil {
                    accessibilityBanner
                }

                hairlineDivider

                HStack(spacing: 0) {
                    clipListPane
                        .frame(width: 315)

                    Rectangle()
                        .fill(MonoTheme.hairlineBorderColor(for: colorScheme))
                        .frame(width: 1)

                    ClipPreviewPane(
                        clip: viewModel.selectedClip,
                        onPaste: { plainOnly in
                            viewModel.pasteSelected(plainTextOnly: plainOnly)
                        },
                        onTogglePin: {
                            viewModel.togglePinSelected()
                        },
                        onDelete: {
                            viewModel.deleteSelected()
                        }
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                hairlineDivider

                footerShortcutBar
            }

            if viewModel.isQuickLookPresented, let clip = viewModel.selectedClip {
                QuickLookPopoverView(
                    clip: clip,
                    onClose: {
                        viewModel.isQuickLookPresented = false
                    },
                    onPaste: {
                        viewModel.isQuickLookPresented = false
                        viewModel.paste(clip, plainTextOnly: false)
                    },
                    onCopyOCR: {
                        viewModel.runQuickAction(.copyOCRText)
                    },
                    onStripTracking: {
                        viewModel.runQuickAction(.stripURLTracking)
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MonoTheme.surfaceColor(for: colorScheme))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15.5, style: .continuous)
                .stroke(MonoTheme.innerHighlightColor(for: colorScheme), lineWidth: 0.5)
                .padding(0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onAppear {
            focusSearchFieldSoon()
        }
        .onChange(of: viewModel.focusSearchTrigger) { _ in
            focusSearchFieldSoon()
        }
    }

    private func focusSearchFieldSoon() {
        DispatchQueue.main.async {
            isSearchFocused = true
        }
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(MonoTheme.hairlineBorderColor(for: colorScheme))
            .frame(height: 1)
    }

    // MARK: - Header (Search + Filter Tabs)

    private var searchAndFilterHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(MonoTheme.accentBlue)

                TextField("Search clipboard history…", text: $viewModel.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))
                    .focused($isSearchFocused)

                if !viewModel.searchQuery.isEmpty {
                    Button {
                        viewModel.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    }
                    .buttonStyle(.plain)
                }

                Text("\(viewModel.clips.count) items")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(MonoTheme.secondaryFillColor(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(MonoTheme.elevatedCardColor(for: colorScheme))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(
                        isSearchFocused
                            ? MonoTheme.accentBlue.opacity(0.75)
                            : MonoTheme.hairlineBorderColor(for: colorScheme),
                        lineWidth: 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            HStack(spacing: 6) {
                ForEach(Array(ClipFilter.allCases.enumerated()), id: \.element.id) { idx, filter in
                    let active = viewModel.activeFilter == filter
                    Button {
                        viewModel.activeFilter = filter
                    } label: {
                        HStack(spacing: 4) {
                            Text(filter.rawValue)
                                .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                            Text("⌘\(idx + 1)")
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .opacity(active ? 0.85 : 0.55)
                        }
                        .foregroundColor(
                            active
                                ? .white
                                : MonoTheme.secondaryTextColor(for: colorScheme)
                        )
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            active
                                ? MonoTheme.accentBlue
                                : MonoTheme.elevatedCardColor(for: colorScheme)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(
                                    active
                                        ? MonoTheme.accentBlue
                                        : MonoTheme.hairlineBorderColor(for: colorScheme),
                                    lineWidth: 1
                                )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                KeycapBadge("Tab", label: "Cycle")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Accessibility Banner

    private var accessibilityBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised.circle.fill")
                .font(.system(size: 14))
                .foregroundColor(MonoTheme.accentBlue)

            Text(
                viewModel.statusBannerMessage
                    ?? "Grant Accessibility permission for instant ⌘V auto-paste into active apps."
            )
            .font(.system(size: 11.5, weight: .medium))
            .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))
            .lineLimit(1)

            Spacer()

            Button("Grant Accessibility") {
                viewModel.requestAccessibility()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(MonoTheme.accentBlue)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(MonoTheme.accentBlue.opacity(colorScheme == .dark ? 0.14 : 0.08))
    }

    // MARK: - Clip List

    private var clipListPane: some View {
        Group {
            if viewModel.clips.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray")
                        .font(.system(size: 24, weight: .light))
                        .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme).opacity(0.6))
                    Text(viewModel.searchQuery.isEmpty ? "History Empty" : "No Matching Clips")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(viewModel.clips) { clip in
                                ClipRowView(
                                    clip: clip,
                                    isSelected: clip.id == viewModel.selectedClip?.id,
                                    onSelect: {
                                        viewModel.selectedClipID = clip.id
                                    },
                                    onPaste: {
                                        viewModel.paste(clip, plainTextOnly: false)
                                    }
                                )
                                .id(clip.id)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: viewModel.selectedClipID) { newID in
                        guard let newID else { return }
                        withAnimation(.easeOut(duration: 0.12)) {
                            proxy.scrollTo(newID, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Footer

    private var footerShortcutBar: some View {
        HStack(spacing: 12) {
            KeycapBadge("↑↓", label: "Select")
            KeycapBadge("↵", label: "Paste")
            KeycapBadge("⌘↵", label: "Plain")
            KeycapBadge("⌘P", label: "Pin")
            KeycapBadge("⌘⌫", label: "Delete")
            Spacer()
            KeycapBadge("Esc", label: "Close")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
