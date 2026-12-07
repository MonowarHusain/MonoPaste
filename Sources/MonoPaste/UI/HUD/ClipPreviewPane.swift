import AppKit
import SwiftUI

public struct ClipPreviewPane: View {
    @Environment(\.colorScheme) private var colorScheme

    public let clip: ClipItem?
    public let onPaste: (Bool) -> Void
    public let onTogglePin: () -> Void
    public let onDelete: () -> Void
    public let onOpenQuickLook: () -> Void
    public let onOpenQuickActions: () -> Void
    public let onCopyOCR: () -> Void

    public init(
        clip: ClipItem?,
        onPaste: @escaping (Bool) -> Void,
        onTogglePin: @escaping () -> Void,
        onDelete: @escaping () -> Void,
        onOpenQuickLook: @escaping () -> Void = {},
        onOpenQuickActions: @escaping () -> Void = {},
        onCopyOCR: @escaping () -> Void = {}
    ) {
        self.clip = clip
        self.onPaste = onPaste
        self.onTogglePin = onTogglePin
        self.onDelete = onDelete
        self.onOpenQuickLook = onOpenQuickLook
        self.onOpenQuickActions = onOpenQuickActions
        self.onCopyOCR = onCopyOCR
    }

    public var body: some View {
        if let clip {
            VStack(alignment: .leading, spacing: 12) {
                headerView(for: clip)

                contentCard(for: clip)

                actionBar(for: clip)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 28, weight: .light))
                    .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme).opacity(0.6))
                Text("No Clip Selected")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                Text("Copy text, links, colors, code, files, or images to see them here.")
                    .font(.system(size: 11.5))
                    .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme).opacity(0.8))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func headerView(for clip: ClipItem) -> some View {
        HStack(spacing: 10) {
            if let icon = AppIconCache.shared.icon(forBundleID: clip.sourceBundleID) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 24, height: 24)
            } else {
                Image(systemName: clip.kind.symbolName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(MonoTheme.accentBlue)
                    .frame(width: 24, height: 24)
                    .background(MonoTheme.secondaryFillColor(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(clip.sourceAppName ?? "Unknown Source")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))

                    Text((clip.languageHint ?? clip.kind.displayName).uppercased())
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(MonoTheme.accentBlue)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(MonoTheme.accentBlue.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                    if clip.isPinned {
                        Text(clip.boardName)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(MonoTheme.secondaryFillColor(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }

                HStack(spacing: 6) {
                    Text(MonoTheme.relativeTimeString(from: clip.lastUsedAt))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))

                    Text("·")
                        .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))

                    if clip.kind == .image || clip.kind == .file {
                        Text(clip.formattedByteSize)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    } else {
                        Text("\(clip.charCount) chars · \(clip.wordCount) words")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    }
                }
            }

            Spacer()

            Button(action: onOpenQuickLook) {
                Image(systemName: "eye")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    .frame(width: 26, height: 26)
                    .background(MonoTheme.elevatedCardColor(for: colorScheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("Quick Look (Space)")

            Button(action: onTogglePin) {
                Image(systemName: clip.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(clip.isPinned ? MonoTheme.accentBlue : MonoTheme.secondaryTextColor(for: colorScheme))
                    .frame(width: 26, height: 26)
                    .background(MonoTheme.elevatedCardColor(for: colorScheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("Pin / Unpin (⌘P)")

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    .frame(width: 26, height: 26)
                    .background(MonoTheme.elevatedCardColor(for: colorScheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("Delete Clip (⌘⌫)")
        }
    }

    @ViewBuilder
    private func contentCard(for clip: ClipItem) -> some View {
        Group {
            if clip.kind == .color,
               let hex = clip.colorHex,
               let nsColor = ContentClassifier.nsColor(fromHex: hex) {
                VStack(alignment: .leading, spacing: 12) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: nsColor))
                        .frame(height: 110)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                        )
                    HStack {
                        Text(hex)
                            .font(.system(size: 16, weight: .bold, design: .monospaced))
                        Spacer()
                        Text(clip.plainText ?? hex)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
            } else if clip.kind == .image,
                      let filename = clip.imageFilename,
                      let image = StorageEngine.shared.loadThumbnail(for: filename) ?? StorageEngine.shared.loadFullImage(for: filename) {
                VStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 195)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Spacer(minLength: 0)
                    if let ocr = clip.ocrText, !ocr.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Label("OCR Text", systemImage: "text.viewfinder")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(MonoTheme.accentBlue)
                                Spacer()
                                Button("Copy Text from Image", action: onCopyOCR)
                                    .buttonStyle(.plain)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(MonoTheme.accentBlue)
                            }
                            Text(ocr)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                                .lineLimit(2)
                        }
                        .padding(8)
                        .background(MonoTheme.secondaryFillColor(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    } else if let label = clip.plainText {
                        Text(label)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(clip.plainText ?? "")
                        .font(.system(
                            size: 12.5,
                            weight: .regular,
                            design: (clip.kind == .link || clip.kind == .file || clip.kind == .code) ? .monospaced : .default
                        ))
                        .foregroundColor(
                            clip.kind == .link
                                ? MonoTheme.accentBlue
                                : MonoTheme.primaryTextColor(for: colorScheme)
                        )
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MonoTheme.elevatedCardColor(for: colorScheme))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func actionBar(for clip: ClipItem) -> some View {
        HStack(spacing: 8) {
            Button(action: { onPaste(false) }) {
                HStack(spacing: 6) {
                    Text("Paste")
                        .font(.system(size: 12, weight: .semibold))
                    Text("↵")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .opacity(0.85)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(MonoTheme.accentBlue)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)

            if clip.kind != .image {
                Button(action: { onPaste(true) }) {
                    HStack(spacing: 6) {
                        Text("Plain")
                            .font(.system(size: 12, weight: .medium))
                        Text("⌘↵")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                    }
                    .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(MonoTheme.elevatedCardColor(for: colorScheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Button(action: onOpenQuickActions) {
                HStack(spacing: 5) {
                    Text("Actions")
                        .font(.system(size: 12, weight: .medium))
                    Text("⌘K")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme))
                }
                .foregroundColor(MonoTheme.primaryTextColor(for: colorScheme))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(MonoTheme.elevatedCardColor(for: colorScheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(MonoTheme.hairlineBorderColor(for: colorScheme), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)

            Spacer()

            if let bundleID = clip.sourceBundleID {
                Text(bundleID)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(MonoTheme.secondaryTextColor(for: colorScheme).opacity(0.75))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }
}
