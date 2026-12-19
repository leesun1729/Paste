import SwiftUI

struct MainHeaderView: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    @Binding var showDetail: Bool
    var searchFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 10) {
            titleArea
            Spacer(minLength: 8)
            searchField
            viewModeToggle
            sortMenu
            ToolbarIconButton(
                icon: "sidebar.right",
                active: showDetail,
                help: settings.t("tooltip.toggleDetails")
            ) {
                withAnimation(.easeOut(duration: 0.18)) { showDetail.toggle() }
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 60)
    }

    // MARK: - Title

    private var titleArea: some View {
        HStack(spacing: 8) {
            Text(settings.filterTitle(store.filter))
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(1)

            Text(settings.f("count.items", store.filteredItems.count))
                .font(.system(size: 10.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(Color.primary.opacity(0.06)))
                .lineLimit(1)

            if settings.pauseMonitoring {
                HStack(spacing: 4) {
                    Image(systemName: "pause.fill").font(.system(size: 8, weight: .bold))
                    Text(settings.t("sidebar.paused")).font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(.orange)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(Color.orange.opacity(0.14)))
                .lineLimit(1)
            }
        }
    }

    // MARK: - Search

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(searchFocused.wrappedValue ? Color.accentColor : Color.secondary)

            TextField(settings.t("header.search"), text: $store.searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .focused(searchFocused)

            if store.searchQuery.isEmpty {
                Text("⌘F")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.tertiary)
            } else {
                Button {
                    store.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary.opacity(0.8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .frame(width: 224, height: 30)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    searchFocused.wrappedValue ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08),
                    lineWidth: 1
                )
        )
        .animation(.easeOut(duration: 0.15), value: searchFocused.wrappedValue)
    }

    // MARK: - View mode

    private var viewModeToggle: some View {
        HStack(spacing: 2) {
            ToolbarIconButton(icon: "list.bullet", active: settings.viewMode == .list, help: settings.t("tooltip.listView")) {
                settings.viewMode = .list
            }
            ToolbarIconButton(icon: "square.grid.2x2", active: settings.viewMode == .grid, help: settings.t("tooltip.gridView")) {
                settings.viewMode = .grid
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
    }

    // MARK: - Sort

    private var sortMenu: some View {
        Menu {
            ForEach(SortOrder.allCases) { order in
                Button {
                    store.sort = order
                } label: {
                    if store.sort == order {
                        Label(settings.t(order.l10nKey), systemImage: "checkmark")
                    } else {
                        Text(settings.t(order.l10nKey))
                    }
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(settings.t("header.sort"))
    }
}
