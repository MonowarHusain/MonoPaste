import AppKit
import SwiftUI

public struct ClipRowView: View {
    @Environment(\.colorScheme) private var colorScheme

    public let clip: ClipItem
    public let isSelected: Bool
    public let stackPosition: Int?
    public let quickActions: [QuickActionItem]
    public let onSelect: () -> Void
    public let onPaste: () -> Void
    public let onQuickAction: (QuickActionKind) -> Void

    public init(
        clip: ClipItem,
        isSelected: Bool,
        stackPosition: Int? = nil,
        quickActions: [QuickActionItem] = [],
        onSelect: @escaping () -> Void,
        onPaste: @escaping () -> Void,
        onQuickAction: @escaping (QuickActionKind) -> Void = { _ in }
    ) {
        self.clip = clip
        self.isSelected = isSelected
        self.stackPosition = stackPosition
        self.quickActions = quickActions
        self.onSelect = onSelect
        self.onPaste = onPaste
        self.onQuickAction = onQuickAction
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 10) {
            leadingBadge

            VStack(alignment: .leading, spacing: 3) {
                Text(clip.compactPreview)
                    .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                    .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                metadataRow
            }

            Spacer(minLength: 4)

            if let stackPosition {
                Text("\(stackPosition)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                    .frame(minWidth: 18, minHeight: 18)
                    .padding(.horizontal, 4)
                    .background(MonoTheme.accentBlue)
                    .clipShape(Capsule())
                    .help("Paste Stack Position #\(stackPosition)")
            }

            if clip.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(MonoTheme.accentBlue)
                    .help("Pinned (\(clip.boardName))")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? MonoTheme.accentBlue.opacity(colorScheme == .dark ? 0.16 : 0.09) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(
                    isSelected ? MonoTheme.accentBlue.opacity(0.85) : Color.clear,
                    lineWidth: 1.25
                )
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            onPaste()
        }
        .onTapGesture(count: 1) {
            onSelect()
        }
        .contextMenu {
            ForEach(quickActions) { action in
                Button {
                    onQuickAction(action.kind)
                } label: {
                    Label(action.title, systemImage: action.symbolName)
                }
            }
        }
    }

    @ViewBuilder
    private var metadataRow: some View {
        let secondary = MonoTheme.secondaryTextColor(for: colorScheme)
        HStack(spacing: 5) {
            if let appName = clip.sourceAppName, !appName.isEmpty {
                Text(appName)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(secondary)
                    .lineLimit(1)
            }

            Text("·")
                .font(.system(size: 10.5))
                .foregroundColor(secondary.opacity(0.6))

            Text(MonoTheme.relativeTimeString(from: clip.lastUsedAt))
                .font(.system(size: 10, weight: .regular, design: .monospaced))
                .foregroundColor(secondary)

            if let lang = clip.languageHint, clip.kind == .code {
                Text(lang)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(MonoTheme.accentBlue)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(MonoTheme.accentBlue.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            } else if clip.kind == .image, let ocr = clip.ocrText, !ocr.isEmpty {
                Text("OCR")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(MonoTheme.accentBlue)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(MonoTheme.accentBlue.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            } else if clip.kind != .image && clip.charCount > 0 {
                Text("·")
                    .font(.system(size: 10.5))
                    .foregroundColor(secondary.opacity(0.6))
                Text("\(clip.charCount)c")
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundColor(secondary)
            }
        }
    }

    @ViewBuilder
    private var leadingBadge: some View {
        if clip.kind == .color,
           let hex = clip.colorHex,
           let nsColor = ContentClassifier.nsColor(fromHex: hex) {
            ZStack {
                Circle()
                    .fill(Color(nsColor: nsColor))
                    .frame(width: 24, height: 24)
                    .overlay(
                        Circle()
                            .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                    )
            }
            .frame(width: 30, height: 30)
            .background(MonoTheme.elevatedCardColor(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
            )
        } else if clip.kind == .image,
                  let filename = clip.imageFilename,
                  let thumb = StorageEngine.shared.loadThumbnail(for: filename) {
            Image(nsImage: thumb)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                )
        } else if let appIcon = AppIconCache.shared.icon(forBundleID: clip.sourceBundleID) {
            Image(nsImage: appIcon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 24, height: 24)
                .padding(3)
                .background(MonoTheme.elevatedCardColor(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                )
        } else {
            Image(systemName: clip.kind.symbolName)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isSelected ? MonoTheme.accentBlue : MonoTheme.secondaryTextColor(for: colorScheme))
                .frame(width: 30, height: 30)
                .background(MonoTheme.elevatedCardColor(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                )
        }
    }
}
