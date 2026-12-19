import SwiftUI

// MARK: - List container

struct ClipboardListView: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    let onSelect: (UUID) -> Void

    var body: some View {
        Group {
            if store.filteredItems.isEmpty {
                emptyState
            } else if settings.viewMode == .list {
                listView
            } else {
                gridView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: List

    private var listView: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 6) {
                    ForEach(store.filteredItems) { item in
                        ClipboardItemRow(item: item) {
                            onSelect(item.id)
                        }
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 18)
            }
            .onChange(of: store.selectedItemID) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.15)) {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
    }

    // MARK: Grid

    private var gridView: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 170, maximum: 224), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(store.filteredItems) { item in
                        ClipboardGridCard(item: item) {
                            onSelect(item.id)
                        }
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 18)
            }
            .onChange(of: store.selectedItemID) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.15)) {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
    }

    // MARK: Empty state

    @ViewBuilder
    private var emptyState: some View {
        if !store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            EmptyStateView(
                icon: "magnifyingglass",
                title: settings.t("empty.search.title"),
                message: settings.t("empty.search.desc"),
                actionTitle: settings.t("empty.clearSearch")
            ) {
                store.searchQuery = ""
            }
        } else if store.items.isEmpty {
            EmptyStateView(
                icon: "clipboard",
                title: settings.t("empty.clipboard.title"),
                message: settings.t("empty.clipboard.desc")
            )
        } else {
            EmptyStateView(
                icon: settings.filterIcon(store.filter),
                title: settings.t("empty.filter.title"),
                message: settings.t("empty.filter.desc")
            )
        }
    }
}

// MARK: - List row

struct ClipboardItemRow: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var actions: AppActions

    let item: ClipboardItem
    let onSelect: () -> Void

    @State private var hovering = false

    private var selected: Bool { store.selectedItemID == item.id }
    private var query: String { store.searchQuery }

    var body: some View {
        HStack(spacing: 12) {
            leadingVisual
            VStack(alignment: .leading, spacing: 4) {
                previewView
                metaLine
            }
            Spacer(minLength: 6)
            trailingArea
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(rowBackground)
        .overlay(rowBorder)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture { onSelect() }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                actions.copy(item)
            }
        )
        .onHover { hovering = $0 }
        .contextMenu { ClipboardContextMenu(item: item) }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(.easeOut(duration: 0.15), value: selected)
    }

    // MARK: Leading visual

    @ViewBuilder
    private var leadingVisual: some View {
        switch item.type {
        case .image:
            if let file = item.imageFile, let thumb = ImageStore.shared.thumbnail(for: file, maxPixel: 160) {
                Color.clear
                    .frame(width: 44, height: 44)
                    .overlay(Image(nsImage: thumb).resizable().scaledToFill())
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                    )
            } else {
                TypeIconBadge(type: .image, size: 44)
            }
        case .color:
            if let parsed = ContentDetector.parseColor(item.content) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: parsed))
                    .frame(width: 44, height: 44)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
                    )
            } else {
                TypeIconBadge(type: item.type, size: 44)
            }
        default:
            TypeIconBadge(type: item.type, size: 44)
        }
    }

    // MARK: Preview

    @ViewBuilder
    private var previewView: some View {
        switch item.type {
        case .image:
            HStack(spacing: 6) {
                Text(settings.t("type.image"))
                    .font(.system(size: 13, weight: .medium))
                if let dims = item.dimensionsDescription {
                    Text(dims)
                        .font(.system(size: 11.5))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        case .color:
            HStack(spacing: 8) {
                Text(item.content.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
                Text(settings.t("type.color"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        case .url:
            highlightedText(item.content, size: 13, weight: .medium, monospaced: false)
                .foregroundStyle(Color.accentColor)
                .lineLimit(1)
                .truncationMode(.middle)
        case .code, .json:
            highlightedText(item.preview, size: 12, weight: .regular, monospaced: true)
                .foregroundStyle(.primary.opacity(0.92))
                .lineLimit(2)
        default:
            highlightedText(item.preview, size: 13, weight: .regular, monospaced: false)
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
    }

    @ViewBuilder
    private func highlightedText(_ text: String, size: CGFloat, weight: Font.Weight, monospaced: Bool) -> some View {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseFont: Font = monospaced
            ? .system(size: size, weight: weight, design: .monospaced)
            : .system(size: size, weight: weight)
        if trimmedQuery.isEmpty {
            Text(text).font(baseFont)
        } else {
            Text(ContentDetector.highlighted(text, query: trimmedQuery, accent: .controlAccentColor))
                .font(baseFont)
        }
    }

    // MARK: Meta line

    private var metaLine: some View {
        HStack(spacing: 7) {
            TypeBadge(text: settings.typeName(item.type), tint: item.type.tint)

            if item.type == .image {
                if let size = item.imageSizeDescription {
                    Text(size)
                }
            } else if item.type == .file {
                Text(item.fileCount == 1 ? settings.t("meta.file") : settings.f("meta.files", item.fileCount))
            } else {
                Text(settings.f("meta.chars", item.charCount))
            }

            if let name = item.sourceAppName, !name.isEmpty {
                HStack(spacing: 3) {
                    SourceAppIcon(bundleID: item.sourceAppBundleID, size: 12)
                    Text(name)
                }
            }

            if item.useCount > 1 {
                Text(settings.f("meta.used", item.useCount))
            }
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    // MARK: Trailing (time / badges / hover actions)

    @ViewBuilder
    private var trailingArea: some View {
        ZStack(alignment: .topTrailing) {
            if hovering {
                HStack(spacing: 4) {
                    HoverIconButton(icon: "doc.on.doc", tint: .accentColor, size: 24, iconSize: 10.5, help: settings.t("action.copy")) {
                        actions.copy(item)
                    }
                    HoverIconButton(
                        icon: item.isFavorite ? "star.fill" : "star",
                        tint: item.isFavorite ? .yellow : .secondary,
                        size: 24, iconSize: 10.5,
                        help: settings.t(item.isFavorite ? "action.unfavorite" : "action.favorite")
                    ) {
                        store.toggleFavorite(item.id)
                    }
                    HoverIconButton(
                        icon: item.isPinned ? "pin.fill" : "pin",
                        tint: item.isPinned ? .orange : .secondary,
                        size: 24, iconSize: 10.5,
                        help: settings.t(item.isPinned ? "action.unpin" : "action.pin")
                    ) {
                        store.togglePin(item.id)
                    }
                    HoverIconButton(icon: "trash", tint: .red, size: 24, iconSize: 10.5, help: settings.t("action.delete")) {
                        actions.delete(item)
                    }
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 6) {
                    if item.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.yellow)
                    }
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.orange)
                    }
                    RelativeTimeText(date: item.timestamp)
                }
                .transition(.opacity)
            }
        }
        .frame(height: 24, alignment: .top)
    }

    // MARK: Row styling

    @ViewBuilder
    private var rowBackground: some View {
        if selected {
            if #available(macOS 26.0, *) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.clear)
                    .glassEffect(.regular.tint(Color.accentColor.opacity(0.22)), in: .rect(cornerRadius: 14))
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.accentColor.opacity(0.14))
            }
        } else {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.075 : 0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.065), lineWidth: 0.75)
                )
        }
    }

    private var rowBorder: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(selected ? Color.accentColor.opacity(0.5) : Color.clear, lineWidth: 1)
    }
}

// MARK: - Grid card

struct ClipboardGridCard: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var actions: AppActions

    let item: ClipboardItem
    let onSelect: () -> Void

    @State private var hovering = false

    private var selected: Bool { store.selectedItemID == item.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                previewArea
                    .frame(height: 104)
                    .frame(maxWidth: .infinity)

                if hovering {
                    HStack(spacing: 3) {
                        HoverIconButton(icon: "doc.on.doc", tint: .accentColor, size: 22, iconSize: 10, help: settings.t("action.copy")) {
                            actions.copy(item)
                        }
                        HoverIconButton(
                            icon: item.isFavorite ? "star.fill" : "star",
                            tint: item.isFavorite ? .yellow : .secondary,
                            size: 22, iconSize: 10,
                            help: settings.t(item.isFavorite ? "action.unfavorite" : "action.favorite")
                        ) {
                            store.toggleFavorite(item.id)
                        }
                        HoverIconButton(
                            icon: item.isPinned ? "pin.fill" : "pin",
                            tint: item.isPinned ? .orange : .secondary,
                            size: 22, iconSize: 10,
                            help: settings.t(item.isPinned ? "action.unpin" : "action.pin")
                        ) {
                            store.togglePin(item.id)
                        }
                        HoverIconButton(icon: "trash", tint: .red, size: 22, iconSize: 10, help: settings.t("action.delete")) {
                            actions.delete(item)
                        }
                    }
                    .padding(5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(.ultraThinMaterial)
                            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
                    )
                    .padding(6)
                    .transition(.opacity)
                } else if item.isPinned || item.isFavorite {
                    HStack(spacing: 4) {
                        if item.isFavorite {
                            Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(.yellow)
                        }
                        if item.isPinned {
                            Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(.orange)
                        }
                    }
                    .padding(7)
                    .background(Capsule().fill(.ultraThinMaterial))
                    .padding(6)
                }
            }

            HStack(spacing: 6) {
                Image(systemName: item.type.iconName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(item.type.tint)
                Text(settings.typeName(item.type))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                RelativeTimeText(date: item.timestamp)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.13) : Color.primary.opacity(hovering ? 0.07 : 0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    selected ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.065),
                    lineWidth: selected ? 1.25 : 0.75
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture { onSelect() }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                actions.copy(item)
            }
        )
        .onHover { hovering = $0 }
        .contextMenu { ClipboardContextMenu(item: item) }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(.easeOut(duration: 0.15), value: selected)
    }

    @ViewBuilder
    private var previewArea: some View {
        switch item.type {
        case .image:
            if let file = item.imageFile, let thumb = ImageStore.shared.thumbnail(for: file, maxPixel: 480) {
                Color.clear
                    .overlay(Image(nsImage: thumb).resizable().scaledToFill())
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.75)
                    )
            } else {
                placeholderBox
            }
        case .color:
            if let parsed = ContentDetector.parseColor(item.content) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: parsed))
                    .overlay(alignment: .bottomLeading) {
                        Text(item.content.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(.black.opacity(0.35)))
                            .padding(7)
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                    )
            } else {
                placeholderBox
            }
        case .url:
            textPreview(item.content, monospaced: false, color: .accentColor, lineLimit: 5)
        default:
            textPreview(item.preview, monospaced: item.type == .code || item.type == .json, color: .primary.opacity(0.92), lineLimit: 5)
        }
    }

    private var placeholderBox: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
            TypeIconBadge(type: item.type, size: 40)
        }
    }

    private func textPreview(_ text: String, monospaced: Bool, color: Color, lineLimit: Int) -> some View {
        let font: Font = monospaced ? .system(size: 11, design: .monospaced) : .system(size: 12)
        return Text(text)
            .font(font)
            .foregroundStyle(color)
            .lineLimit(lineLimit)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.75)
            )
    }
}

// MARK: - Shared context menu

struct ClipboardContextMenu: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var actions: AppActions
    let item: ClipboardItem

    var body: some View {
        Button(settings.t("action.copy")) { actions.copy(item) }
        Button(settings.t("action.paste")) { actions.paste(item) }
        Divider()
        Button(settings.t(item.isPinned ? "action.unpin" : "action.pin")) { store.togglePin(item.id) }
        Button(settings.t(item.isFavorite ? "action.unfavorite" : "action.favorite")) { store.toggleFavorite(item.id) }
        if item.type == .url {
            Button(settings.t("action.openLink")) { actions.openURL(item) }
        }
        if item.type == .email {
            Button(settings.t("action.composeEmail")) { actions.composeEmail(item) }
        }
        if item.type == .file {
            Button(settings.t("action.revealInFinder")) { actions.revealFiles(item) }
        }
        if item.type == .image {
            Button(settings.t("action.revealInFinder")) { actions.revealImage(item) }
        }
        Divider()
        Button(settings.t("action.delete"), role: .destructive) { actions.delete(item) }
    }
}
