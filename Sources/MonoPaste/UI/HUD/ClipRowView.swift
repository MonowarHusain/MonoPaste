import AppKit
import SwiftUI

public struct ClipRowView: View {
    @Environment(\.colorScheme) private var colorScheme

    public let clip: ClipItem
    public let isSelected: Bool
    public let onSelect: () -> Void
    public let onPaste: () -> Void

    public var body: some View {
        HStack(alignment: .center, spacing: 10) {
            leadingBadge

            VStack(alignment: .leading, spacing: 3) {
                Text(clip.compactPreview)
                    .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                    .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    if let appName = clip.sourceAppName, !appName.isEmpty {
                        Text(appName)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                            .lineLimit(1)
                    }

                    Text("·")
                        .font(.system(size: 10.5))
                        .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme).opacity(0.6))

                    Text(MonoTheme.relativeTimeString(from: clip.lastUsedAt))
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))

                    if clip.kind != .image && clip.charCount > 0 {
                        Text("·")
                            .font(.system(size: 10.5))
                            .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme).opacity(0.6))
                        Text("\(clip.charCount)c")
                            .font(.system(size: 10, weight: .regular, design: .monospaced))
                            .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    }
                }
            }

            Spacer(minLength: 4)

            if clip.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(MonoTheme.accentBlue)
                    .help("Pinned")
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
    }

    @ViewBuilder
    private var leadingBadge: some View {
        if clip.kind == .image,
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
