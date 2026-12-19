import SwiftUI

struct SidebarView: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    @Binding var showSettings: Bool

    private let libraryFilters: [SidebarFilter] = [.all, .favorites, .pinned]

    var body: some View {
        VStack(spacing: 0) {
            brandHeader

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    sectionLabel(settings.t("sidebar.library"))
                        .padding(.top, 8)

                    ForEach(Array(libraryFilters.enumerated()), id: \.offset) { _, filter in
                        SidebarFilterRow(
                            icon: settings.filterIcon(filter),
                            tint: settings.filterTint(filter),
                            label: settings.filterTitle(filter),
                            count: store.count(for: filter),
                            isActive: !showSettings && store.filter == filter
                        ) {
                            showSettings = false
                            store.filter = filter
                        }
                    }

                    sectionLabel(settings.t("sidebar.types"))
                        .padding(.top, 14)

                    ForEach(ClipboardCategory.allCases) { category in
                        let filter = SidebarFilter.category(category)
                        SidebarFilterRow(
                            icon: category.iconName,
                            tint: category.tint,
                            label: settings.t(category.l10nKey),
                            count: store.count(for: filter),
                            isActive: !showSettings && store.filter == filter
                        ) {
                            showSettings = false
                            store.filter = filter
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }

            bottomArea
        }
    }

    // MARK: - Header

    private var brandHeader: some View {
        HStack(spacing: 9) {
            BrandMark(size: 26)
            Text(settings.t("app.name"))
                .font(.system(size: 15.5, weight: .semibold))
            Spacer()
            Keycap(text: settings.hotkey.display)
        }
        .padding(.horizontal, 14)
        .padding(.top, 15)
        .padding(.bottom, 8)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 9.5, weight: .bold))
            .tracking(1.1)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
    }

    // MARK: - Bottom

    private var bottomArea: some View {
        VStack(spacing: 8) {
            storageCard
            monitoringRow
            settingsRow
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 10)
        .padding(.top, 6)
    }

    private var storageCard: some View {
        let count = store.items.count
        let maxCount = max(50, settings.maxItems)
        let ratio = min(1.0, Double(count) / Double(maxCount))
        let maxFormatted = NumberFormatter.localizedString(from: NSNumber(value: maxCount), number: .decimal)
        let used = ImageStore.shared.totalBytes()
        let byteFormatter = ByteCountFormatter()
        byteFormatter.countStyle = .file

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(settings.t("settings.storage").uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.0)
                    .foregroundStyle(.tertiary)
                Spacer()
                Text(byteFormatter.string(fromByteCount: used))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.36, green: 0.52, blue: 0.99), Color(red: 0.63, green: 0.38, blue: 0.98)],
                                startPoint: .leading, endPoint: .trailing
                            )
                        )
                        .frame(width: max(4, geo.size.width * ratio))
                }
            }
            .frame(height: 4)
            Text(settings.f("sidebar.storage", count, maxFormatted))
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.75)
                )
        )
    }

    private var monitoringRow: some View {
        let paused = settings.pauseMonitoring
        return Button {
            settings.pauseMonitoring.toggle()
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill((paused ? Color.orange : Color.green).opacity(0.22))
                        .frame(width: 14, height: 14)
                    Circle()
                        .fill(paused ? Color.orange : Color.green)
                        .frame(width: 6, height: 6)
                }
                Text(settings.t(paused ? "sidebar.paused" : "sidebar.monitoring"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(paused ? .orange : .secondary)
                Spacer()
                Image(systemName: paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarButtonStyle())
        .help(settings.t("settings.pause.desc"))
    }

    private var settingsRow: some View {
        Button {
            showSettings.toggle()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 16)
                Text(settings.t("sidebar.settings"))
                    .font(.system(size: 13, weight: showSettings ? .semibold : .medium))
                Spacer()
            }
            .foregroundStyle(showSettings ? Color.accentColor : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarButtonStyle(active: showSettings))
    }
}

// MARK: - Sidebar button style

struct SidebarButtonStyle: ButtonStyle {
    var active: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        SidebarButtonBody(configuration: configuration, active: active)
    }
}

private struct SidebarButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let active: Bool
    @State private var hovering = false

    var body: some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(active ? Color.accentColor.opacity(0.15) : Color.primary.opacity(hovering ? 0.06 : 0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(active ? Color.accentColor.opacity(0.22) : Color.clear, lineWidth: 0.75)
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

// MARK: - Sidebar filter row

struct SidebarFilterRow: View {
    let icon: String
    let tint: Color
    let label: String
    let count: Int
    let isActive: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isActive ? tint : Color.secondary)
                    .frame(width: 16)

                Text(label)
                    .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? Color.primary : Color.primary.opacity(0.82))

                Spacer(minLength: 4)

                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(isActive ? tint : Color.secondary.opacity(0.75))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarButtonStyle(active: isActive))
        .onHover { hovering = $0 }
    }
}
