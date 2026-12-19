import SwiftUI
import AppKit

struct PopupView: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var actions: AppActions
    @EnvironmentObject private var permissions: PermissionState

    @FocusState private var searchFocused: Bool

    var body: some View {
        ZStack {
            GlassBackdrop(cornerRadius: 24)

            VStack(spacing: 0) {
                header
                hairline
                permissionBanner
                content
                hairline
                footer
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .glassBorder(cornerRadius: 24)
        .ignoresSafeArea()
        .onAppear { focusSearch() }
        .onReceive(NotificationCenter.default.publisher(for: .popupDidShow)) { _ in
            focusSearch()
        }
        .onReceive(NotificationCenter.default.publisher(for: .popupDidHide)) { _ in
            searchFocused = false
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.07))
            .frame(height: 1)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(searchFocused ? Color.accentColor : Color.secondary)
                .animation(.easeOut(duration: 0.15), value: searchFocused)

            TextField(settings.t("popup.placeholder"), text: $store.popupQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .focused($searchFocused)

            if !store.popupQuery.isEmpty {
                Button {
                    store.popupQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary.opacity(0.8))
                }
                .buttonStyle(.plain)
            } else {
                Keycap(text: settings.hotkey.display)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
    }

    // MARK: - Permission banner

    @ViewBuilder
    private var permissionBanner: some View {
        if settings.autoPaste && !permissions.accessibilityTrusted {
            VStack(spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                    Text(settings.t("popup.permission"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Button(settings.t("popup.openSettings")) {
                        permissions.requestAccess()
                    }
                    .buttonStyle(GlassPillButtonStyle(cornerRadius: 7, hPad: 9, vPad: 4))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.orange.opacity(0.07))
                hairline
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        let items = store.popupFilteredItems
        if items.isEmpty {
            VStack(spacing: 8) {
                Spacer()
                Image(systemName: store.items.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(.secondary.opacity(0.7))
                Text(settings.t(store.items.isEmpty ? "popup.empty.title" : "popup.noMatch.title"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.88))
                Text(settings.t(store.items.isEmpty ? "popup.empty.desc" : "popup.noMatch.desc"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 24)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 3) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            PopupItemRow(
                                item: item,
                                isSelected: index == store.popupIndex,
                                query: store.popupQuery,
                                onHover: {
                                    if store.popupIndex != index {
                                        store.popupIndex = index
                                    }
                                },
                                onSelect: {
                                    store.popupIndex = index
                                    actions.paste(item)
                                }
                            )
                            .id(item.id)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                }
                .onChange(of: store.popupScrollNonce) { _, _ in
                    let list = store.popupFilteredItems
                    guard list.indices.contains(store.popupIndex) else { return }
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(list[store.popupIndex].id, anchor: .center)
                    }
                }
                .onChange(of: store.popupQuery) { _, _ in
                    if let first = store.popupFilteredItems.first {
                        proxy.scrollTo(first.id, anchor: .top)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 11) {
            hint("↑↓", settings.t("popup.navigate"))
            hint("↵", settings.t("popup.paste"))
            hint("⌥↵", settings.t("popup.copy"))
            hint("⌘P", settings.t("popup.pin"))
            hint("esc", settings.t("popup.close"))
            Spacer(minLength: 4)
            Text(settings.f("popup.items", store.popupFilteredItems.count))
                .font(.system(size: 10.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .frame(height: 36)
        .background(Color.primary.opacity(0.02))
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Keycap(text: key)
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func focusSearch() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            searchFocused = true
        }
    }
}

// MARK: - Popup row

struct PopupItemRow: View {
    @EnvironmentObject private var settings: AppSettings
    let item: ClipboardItem
    let isSelected: Bool
    let query: String
    let onHover: () -> Void
    let onSelect: () -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 11) {
            leadingVisual

            VStack(alignment: .leading, spacing: 3) {
                previewView
                metaLine
            }

            Spacer(minLength: 4)

            trailing
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(rowBackground)
        .overlay(rowBorder)
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .onTapGesture { onSelect() }
        .onHover { inside in
            hovering = inside
            if inside { onHover() }
        }
        .animation(.easeOut(duration: 0.1), value: isSelected)
    }

    @ViewBuilder
    private var leadingVisual: some View {
        switch item.type {
        case .image:
            if let file = item.imageFile, let thumb = ImageStore.shared.thumbnail(for: file, maxPixel: 160) {
                Color.clear
                    .frame(width: 40, height: 40)
                    .overlay(Image(nsImage: thumb).resizable().scaledToFill())
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                    )
            } else {
                TypeIconBadge(type: .image, size: 40)
            }
        case .color:
            if let parsed = ContentDetector.parseColor(item.content) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(nsColor: parsed))
                    .frame(width: 40, height: 40)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
                    )
            } else {
                TypeIconBadge(type: item.type, size: 40)
            }
        default:
            TypeIconBadge(type: item.type, size: 40)
        }
    }

    @ViewBuilder
    private var previewView: some View {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        switch item.type {
        case .image:
            HStack(spacing: 6) {
                Text(settings.t("type.image"))
                    .font(.system(size: 13, weight: .medium))
                if let dims = item.dimensionsDescription {
                    Text(dims)
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        case .color:
            Text(item.content.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .lineLimit(1)
        case .url:
            let base = trimmedQuery.isEmpty
                ? Text(item.content).font(.system(size: 13, weight: .medium))
                : Text(ContentDetector.highlighted(item.content, query: trimmedQuery, accent: .controlAccentColor))
                    .font(.system(size: 13, weight: .medium))
            base
                .foregroundStyle(Color.accentColor)
                .lineLimit(1)
                .truncationMode(.middle)
        case .code, .json:
            let base = trimmedQuery.isEmpty
                ? Text(item.preview).font(.system(size: 12, design: .monospaced))
                : Text(ContentDetector.highlighted(item.preview, query: trimmedQuery, accent: .controlAccentColor))
                    .font(.system(size: 12, design: .monospaced))
            base
                .foregroundStyle(.primary.opacity(0.92))
                .lineLimit(2)
        default:
            let base = trimmedQuery.isEmpty
                ? Text(item.preview).font(.system(size: 13))
                : Text(ContentDetector.highlighted(item.preview, query: trimmedQuery, accent: .controlAccentColor))
                    .font(.system(size: 13))
            base
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
    }

    private var metaLine: some View {
        HStack(spacing: 6) {
            TypeBadge(text: settings.typeName(item.type), tint: item.type.tint)

            if item.type == .image {
                if let size = item.imageSizeDescription { Text(size) }
            } else if item.type == .file {
                Text(item.fileCount == 1 ? settings.t("meta.file") : settings.f("meta.files", item.fileCount))
            } else {
                Text(settings.f("meta.chars", item.charCount))
            }

            if let name = item.sourceAppName, !name.isEmpty {
                HStack(spacing: 3) {
                    SourceAppIcon(bundleID: item.sourceAppBundleID, size: 11)
                    Text(name).lineLimit(1)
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

    private var trailing: some View {
        HStack(spacing: 6) {
            if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.orange)
            }
            if item.isFavorite {
                Image(systemName: "star.fill")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.yellow)
            }
            RelativeTimeText(date: item.timestamp)
            if isSelected {
                Keycap(text: "↵")
            }
        }
    }

    @ViewBuilder
    private var rowBackground: some View {
        if isSelected {
            if #available(macOS 26.0, *) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.clear)
                    .glassEffect(.regular.tint(Color.accentColor.opacity(0.24)), in: .rect(cornerRadius: 11))
            } else {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.accentColor.opacity(0.14))
            }
        } else {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.055 : 0))
        }
    }

    private var rowBorder: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .strokeBorder(isSelected ? Color.accentColor.opacity(0.42) : Color.clear, lineWidth: 1)
    }
}
