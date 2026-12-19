import SwiftUI
import AppKit

struct DetailPane: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var actions: AppActions

    var body: some View {
        Group {
            if let item = store.selectedItem {
                detailContent(item)
            } else {
                emptyView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Empty

    private var emptyView: some View {
        VStack(spacing: 8) {
            Image(systemName: "sidebar.right")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(.tertiary)
            Text(settings.t("detail.empty.title"))
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
            Text(settings.t("detail.empty.desc"))
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 200)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }

    // MARK: - Content

    private func detailContent(_ item: ClipboardItem) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(settings.t("detail.title").uppercased())
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                Spacer()
                TypeBadge(text: settings.typeName(item.type), tint: item.type.tint)
            }
            .padding(.horizontal, 16)
            .padding(.top, 13)
            .padding(.bottom, 8)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    GlassCard(cornerRadius: 14, padding: 12) {
                        previewBody(item)
                    }
                    infoCard(item)
                    actionButtons(item)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 16)
            }
        }
    }

    // MARK: - Preview

    @ViewBuilder
    private func previewBody(_ item: ClipboardItem) -> some View {
        switch item.type {
        case .image:
            VStack(spacing: 9) {
                if let file = item.imageFile, let image = ImageStore.shared.image(for: file) {
                    Color.clear
                        .frame(height: 160)
                        .overlay(
                            Image(nsImage: image)
                                .resizable()
                                .scaledToFit()
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                } else {
                    Text(settings.t("detail.image"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 90)
                }
                HStack {
                    if let dims = item.dimensionsDescription {
                        Text([dims, item.imageSizeDescription].compactMap { $0 }.joined(separator: " · "))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    smallActionButton(icon: "folder", title: settings.t("action.revealInFinder")) {
                        actions.revealImage(item)
                    }
                }
            }

        case .color:
            VStack(spacing: 9) {
                if let parsed = ContentDetector.parseColor(item.content) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: parsed))
                        .frame(height: 110)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
                        )
                    Text(item.content.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .textSelection(.enabled)
                } else {
                    Text(item.content).font(.system(size: 12)).textSelection(.enabled)
                }
            }

        case .url:
            VStack(alignment: .leading, spacing: 9) {
                Text(item.content)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                smallActionButton(icon: "arrow.up.right.square", title: settings.t("action.openLink")) {
                    actions.openURL(item)
                }
            }

        case .email:
            VStack(alignment: .leading, spacing: 9) {
                Text(item.content)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .textSelection(.enabled)
                smallActionButton(icon: "envelope", title: settings.t("action.composeEmail")) {
                    actions.composeEmail(item)
                }
            }

        case .file:
            VStack(alignment: .leading, spacing: 8) {
                let paths = item.fileURLs ?? item.content.components(separatedBy: "\n").filter { !$0.isEmpty }
                ForEach(Array(paths.prefix(6).enumerated()), id: \.offset) { _, path in
                    HStack(spacing: 7) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                            .resizable()
                            .frame(width: 20, height: 20)
                        Text(URL(fileURLWithPath: path).lastPathComponent)
                            .font(.system(size: 12))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 0)
                    }
                }
                if paths.count > 6 {
                    Text("+\(paths.count - 6)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Spacer()
                    smallActionButton(icon: "folder", title: settings.t("action.revealInFinder")) {
                        actions.revealFiles(item)
                    }
                }
            }

        case .code, .json:
            let raw = item.type == .json ? ContentDetector.prettyJSON(item.content) : item.content
            let text = raw.count > 4000 ? String(raw.prefix(4000)) + "\n…" : raw
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.primary.opacity(0.92))
                .lineSpacing(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

        default:
            let text = item.content.count > 4000 ? String(item.content.prefix(4000)) + "\n…" : item.content
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(.primary.opacity(0.92))
                .lineSpacing(3)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func smallActionButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 11, weight: .medium))
            }
        }
        .buttonStyle(GlassPillButtonStyle(cornerRadius: 8, hPad: 9, vPad: 5))
    }

    // MARK: - Info

    private func infoCard(_ item: ClipboardItem) -> some View {
        GlassCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                infoRow(settings.t("meta.type")) {
                    HStack(spacing: 5) {
                        Image(systemName: item.type.iconName)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(item.type.tint)
                        Text(settings.typeName(item.type))
                    }
                }

                infoRow(settings.t("meta.source")) {
                    HStack(spacing: 5) {
                        if let name = item.sourceAppName, !name.isEmpty {
                            SourceAppIcon(bundleID: item.sourceAppBundleID, size: 13)
                            Text(name)
                        } else {
                            Text("—").foregroundStyle(.secondary)
                        }
                    }
                }

                infoRow(settings.t("meta.size")) {
                    Text(sizeDescription(item))
                }

                infoRow(settings.t("meta.copiedAt")) {
                    Text(absoluteDate(item.timestamp))
                }

                infoRow(settings.t("meta.usedCount")) {
                    Text("\(item.useCount)×")
                }
            }
        }
    }

    private func infoRow<Content: View>(_ label: String, @ViewBuilder value: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 76, alignment: .leading)
            value()
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    private func sizeDescription(_ item: ClipboardItem) -> String {
        switch item.type {
        case .image:
            let parts = [item.dimensionsDescription, item.imageSizeDescription].compactMap { $0 }
            return parts.isEmpty ? "—" : parts.joined(separator: " · ")
        case .file:
            return item.fileCount == 1 ? settings.t("meta.file") : settings.f("meta.files", item.fileCount)
        default:
            let chars = settings.f("meta.chars", item.charCount)
            let words = settings.f("meta.words", item.wordCount)
            let lines = settings.f("meta.lines", item.lineCount)
            return [chars, words, lines].joined(separator: " · ")
        }
    }

    private func absoluteDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    // MARK: - Actions

    private func actionButtons(_ item: ClipboardItem) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    actions.copy(item)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.doc.fill")
                        Text(settings.t("action.copy"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GlassPillButtonStyle(prominent: true, cornerRadius: 10, hPad: 8, vPad: 7))

                Button {
                    actions.paste(item)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down.doc.fill")
                        Text(settings.t("action.paste"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GlassPillButtonStyle(cornerRadius: 10, hPad: 8, vPad: 7))
            }

            HStack(spacing: 8) {
                DetailToggleChip(
                    icon: item.isPinned ? "pin.fill" : "pin",
                    title: settings.t(item.isPinned ? "action.unpin" : "action.pin"),
                    active: item.isPinned,
                    tint: .orange
                ) {
                    store.togglePin(item.id)
                }

                DetailToggleChip(
                    icon: item.isFavorite ? "star.fill" : "star",
                    title: settings.t(item.isFavorite ? "action.unfavorite" : "action.favorite"),
                    active: item.isFavorite,
                    tint: .yellow
                ) {
                    store.toggleFavorite(item.id)
                }

                Spacer(minLength: 0)

                HoverIconButton(icon: "trash", tint: .red, size: 30, iconSize: 12, help: settings.t("action.delete")) {
                    actions.delete(item)
                }
            }
        }
    }
}

// MARK: - Detail toggle chip

struct DetailToggleChip: View {
    let icon: String
    let title: String
    let active: Bool
    let tint: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(active ? tint : Color.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? tint.opacity(0.16) : Color.primary.opacity(hovering ? 0.09 : 0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(active ? tint.opacity(0.32) : Color.primary.opacity(0.07), lineWidth: 0.75)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
