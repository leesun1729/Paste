import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var actions: AppActions
    @EnvironmentObject private var permissions: PermissionState

    @Binding var showSettings: Bool

    @State private var showClearConfirm = false
    @State private var launchError = false

    private let retentionOptions: [Int] = [7, 14, 30, 90, 0]
    private let maxItemOptions: [Int] = [500, 1000, 2000, 5000]

    var body: some View {
        VStack(spacing: 0) {
            header
            hairline
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 16) {
                    appearanceSection
                    behaviorSection
                    shortcutSection
                    startupSection
                    dataSection
                    privacySection
                    permissionsSection
                    aboutSection
                }
                .frame(maxWidth: 640)
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
        }
        .alert(settings.t("settings.clearAll.confirmTitle"), isPresented: $showClearConfirm) {
            Button(settings.t("settings.clear"), role: .destructive) {
                actions.clearAllData()
            }
            Button(settings.t("settings.cancel"), role: .cancel) {}
        } message: {
            Text(settings.t("settings.clearAll.confirmDesc"))
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                showSettings = false
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text(settings.t("settings.back"))
                        .font(.system(size: 12.5, weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.05)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Text(settings.t("settings.title"))
                .font(.system(size: 17, weight: .semibold))

            Spacer()
        }
        .padding(.horizontal, 18)
        .frame(height: 60)
    }

    private var hairline: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.07))
            .frame(height: 1)
    }

    // MARK: - Sections

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            GlassCard(cornerRadius: 16, padding: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    content()
                }
            }
        }
    }

    private func settingRow<Content: View>(_ title: String, _ desc: String? = nil, @ViewBuilder trailing: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                if let desc {
                    Text(desc)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineSpacing(1.5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
    }

    private func block<Content: View>(_ title: String, _ desc: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
            if let desc {
                Text(desc)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content()
                .padding(.top, 1)
        }
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.06))
            .frame(height: 1)
    }

    private func toggle(_ binding: Binding<Bool>) -> some View {
        Toggle("", isOn: binding)
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small)
            .tint(.accentColor)
    }

    // MARK: Appearance

    private var appearanceSection: some View {
        section(settings.t("settings.appearance")) {
            settingRow(settings.t("settings.theme")) {
                HStack(spacing: 6) {
                    ForEach(AppTheme.allCases) { theme in
                        ChoiceChip(
                            title: settings.t(theme.l10nKey),
                            icon: theme.iconName,
                            selected: settings.theme == theme
                        ) {
                            settings.theme = theme
                        }
                    }
                }
            }
            rowDivider
            settingRow(settings.t("settings.language")) {
                HStack(spacing: 6) {
                    ForEach(AppLanguage.allCases) { language in
                        ChoiceChip(
                            title: settings.t(language.l10nKey),
                            selected: settings.language == language
                        ) {
                            settings.language = language
                        }
                    }
                }
            }
        }
    }

    // MARK: Behavior

    private var behaviorSection: some View {
        section(settings.t("settings.behavior")) {
            settingRow(settings.t("settings.autoPaste"), settings.t("settings.autoPaste.desc")) {
                toggle($settings.autoPaste)
            }
            rowDivider
            settingRow(settings.t("settings.sounds"), settings.t("settings.sounds.desc")) {
                toggle($settings.playSounds)
            }
            rowDivider
            settingRow(settings.t("settings.nearMouse"), settings.t("settings.nearMouse.desc")) {
                toggle($settings.showNearMouse)
            }
        }
    }

    // MARK: Shortcut

    private var shortcutSection: some View {
        section(settings.t("settings.shortcut")) {
            settingRow(settings.t("settings.shortcut.title"), settings.t("settings.shortcut.desc")) {
                KeyRecorderButton()
            }
            HStack(alignment: .top, spacing: 8) {
                Text(settings.t("settings.shortcut.hint"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(settings.t("settings.shortcut.reset")) {
                    _ = settings.resetHotkey()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(settings.hotkey == .default ? Color.secondary.opacity(0.6) : Color.accentColor)
                .disabled(settings.hotkey == .default)
            }
        }
    }

    // MARK: Startup

    private var startupSection: some View {
        section(settings.t("settings.startup")) {
            settingRow(settings.t("settings.launchAtLogin"), settings.t("settings.launchAtLogin.desc")) {
                toggle(Binding(
                    get: { settings.launchAtLogin },
                    set: { newValue in
                        if LaunchAtLogin.set(newValue) {
                            settings.launchAtLogin = newValue
                            launchError = false
                        } else {
                            settings.launchAtLogin = LaunchAtLogin.isEnabled
                            launchError = true
                        }
                    }
                ))
            }
            if launchError {
                Text(settings.t("settings.launchFailed"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Data

    private var dataSection: some View {
        section(settings.t("settings.data")) {
            block(settings.t("settings.retention"), settings.t("settings.retention.desc")) {
                HStack(spacing: 6) {
                    ForEach(retentionOptions, id: \.self) { days in
                        ChoiceChip(
                            title: days == 0 ? settings.t("settings.forever") : settings.f("settings.days", days),
                            selected: settings.retentionDays == days
                        ) {
                            settings.retentionDays = days
                        }
                    }
                }
            }

            rowDivider

            block(settings.t("settings.maxItems"), settings.t("settings.maxItems.desc")) {
                HStack(spacing: 6) {
                    ForEach(maxItemOptions, id: \.self) { value in
                        ChoiceChip(
                            title: NumberFormatter.localizedString(from: NSNumber(value: value), number: .decimal),
                            selected: settings.maxItems == value
                        ) {
                            settings.maxItems = value
                        }
                    }
                }
            }

            rowDivider

            VStack(alignment: .leading, spacing: 8) {
                Text(settings.t("settings.storage"))
                    .font(.system(size: 13, weight: .medium))
                Text(settings.f("settings.storageSummary", store.items.count, ImageStore.shared.formattedTotalBytes()))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    smallButton(icon: "folder", title: settings.t("settings.reveal")) {
                        actions.revealStorage()
                    }
                    smallButton(icon: "square.and.arrow.up", title: settings.t("settings.export")) {
                        actions.exportBackup()
                    }
                    smallButton(icon: "square.and.arrow.down", title: settings.t("settings.import")) {
                        actions.importBackup()
                    }
                }
                .padding(.top, 1)
            }

            rowDivider

            settingRow(settings.t("settings.clearAll"), settings.t("settings.clearAll.desc")) {
                Button {
                    showClearConfirm = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trash")
                        Text(settings.t("settings.clearAll"))
                    }
                    .foregroundStyle(.red)
                }
                .buttonStyle(GlassPillButtonStyle(cornerRadius: 9, hPad: 11, vPad: 6))
            }
        }
    }

    private func smallButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                Text(title).font(.system(size: 11.5, weight: .medium))
            }
        }
        .buttonStyle(GlassPillButtonStyle(cornerRadius: 8, hPad: 10, vPad: 5))
    }

    // MARK: Privacy

    private var privacySection: some View {
        section(settings.t("settings.privacy")) {
            settingRow(settings.t("settings.ignoreConfidential"), settings.t("settings.ignoreConfidential.desc")) {
                toggle($settings.ignoreConfidential)
            }
            rowDivider
            settingRow(settings.t("settings.pause"), settings.t("settings.pause.desc")) {
                toggle($settings.pauseMonitoring)
            }
        }
    }

    // MARK: Permissions

    private var permissionsSection: some View {
        section(settings.t("settings.permissions")) {
            settingRow(settings.t("settings.accessibility"), settings.t("settings.accessibility.desc")) {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: permissions.accessibilityTrusted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(settings.t(permissions.accessibilityTrusted ? "settings.accessibility.granted" : "settings.accessibility.denied"))
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(permissions.accessibilityTrusted ? Color.green : Color.orange)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill((permissions.accessibilityTrusted ? Color.green : Color.orange).opacity(0.13))
                    )
                    .fixedSize()

                    Button(settings.t(permissions.accessibilityTrusted ? "settings.accessibility.open" : "settings.accessibility.request")) {
                        if permissions.accessibilityTrusted {
                            Permissions.openAccessibilitySettings()
                        } else {
                            permissions.requestAccess()
                        }
                    }
                    .buttonStyle(GlassPillButtonStyle(cornerRadius: 8, hPad: 10, vPad: 5))
                    .fixedSize()
                }
            }
        }
    }

    // MARK: About

    private var aboutSection: some View {
        section(settings.t("settings.about")) {
            HStack(spacing: 12) {
                BrandMark(size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Paste")
                        .font(.system(size: 15, weight: .semibold))
                    Text(settings.f("settings.version", appVersion))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text(settings.t("settings.tagline"))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
            }

            rowDivider

            settingRow(settings.t("settings.uninstall"), settings.t("settings.uninstall.desc")) {
                Button {
                    actions.uninstallApp()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trash")
                        Text(settings.t("settings.uninstall.button"))
                    }
                    .foregroundStyle(.red)
                }
                .buttonStyle(GlassPillButtonStyle(cornerRadius: 9, hPad: 11, vPad: 6))
            }

            rowDivider

            settingRow(settings.t("settings.quit"), settings.t("settings.quit.desc")) {
                Button {
                    actions.quit()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "power")
                        Text(settings.t("settings.quit"))
                    }
                }
                .buttonStyle(GlassPillButtonStyle(prominent: true, tint: .red, cornerRadius: 9, hPad: 11, vPad: 6))
            }
        }
    }

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "2.0.0"
    }
}

// MARK: - Choice chip

struct ChoiceChip: View {
    let title: String
    var icon: String? = nil
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 10.5, weight: .medium))
                }
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.85))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor : Color.primary.opacity(hovering ? 0.10 : 0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(selected ? Color.white.opacity(0.18) : Color.primary.opacity(0.07), lineWidth: 0.75)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: selected)
    }
}

// MARK: - Key recorder

struct KeyRecorderButton: View {
    @EnvironmentObject private var settings: AppSettings

    @State private var recording = false
    @State private var monitor: Any?
    @State private var errorText: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            Button {
                if recording {
                    stop()
                } else {
                    start()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: recording ? "record.circle" : "keyboard")
                        .font(.system(size: 11, weight: .semibold))
                    Text(recording ? settings.t("settings.shortcut.recording") : settings.hotkey.display)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
            }
            .buttonStyle(GlassPillButtonStyle(prominent: recording, cornerRadius: 9, hPad: 12, vPad: 6))
            .fixedSize()

            if let errorText {
                Text(errorText)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 240, alignment: .trailing)
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        errorText = nil
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            guard recording else { return event }

            if Hotkey.isModifierKey(event.keyCode) {
                return nil
            }

            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == 53 && flags.isEmpty {
                stop()
                return nil
            }

            guard let hotkey = Hotkey.from(event: event) else {
                errorText = settings.t("settings.shortcut.invalid")
                return nil
            }

            if settings.updateHotkey(hotkey) {
                errorText = nil
            } else {
                errorText = settings.t("settings.shortcut.conflict")
            }
            stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
