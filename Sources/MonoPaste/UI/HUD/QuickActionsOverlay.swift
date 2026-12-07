import SwiftUI

/// Floating `⌘K` Quick Actions command palette overlay.
public struct QuickActionsOverlay: View {
    @Environment(\.colorScheme) private var colorScheme

    public let clip: ClipItem
    public let actions: [QuickActionItem]
    public let onSelectAction: (QuickActionKind) -> Void
    public let onClose: () -> Void

    public init(
        clip: ClipItem,
        actions: [QuickActionItem],
        onSelectAction: @escaping (QuickActionKind) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.clip = clip
        self.actions = actions
        self.onSelectAction = onSelectAction
        self.onClose = onClose
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(colorScheme == .dark ? 0.50 : 0.22)
                .onTapGesture(perform: onClose)

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "bolt.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(MonoTheme.accentBlue)
                    Text("Quick Actions")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))
                    Text("· \(clip.languageHint ?? clip.kind.displayName)")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    Spacer()
                    KeycapBadge("Esc", label: "Close")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(actions) { action in
                            Button {
                                onSelectAction(action.kind)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: action.symbolName)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundColor(
                                            action.kind == .deleteItem
                                                ? .red
                                                : MonoTheme.accentBlue
                                        )
                                        .frame(width: 20)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(action.title)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundColor(
                                                action.kind == .deleteItem
                                                    ? .red
                                                    : MonoTheme.primaryTextColor(for: colorScheme)
                                            )
                                        if let subtitle = action.subtitle {
                                            Text(subtitle)
                                                .font(.system(size: 10.5))
                                                .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                                        }
                                    }

                                    Spacer()

                                    if let hint = action.shortcutHint {
                                        KeycapBadge(hint)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(MonoTheme.secondaryFillColor(for: colorScheme).opacity(0.65))
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(10)
                }
            }
            .frame(width: 420, height: 350)
            .background(MonoTheme.elevatedCardColor(for: colorScheme))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: Color.black.opacity(0.32), radius: 22, y: 10)
        }
    }
}
