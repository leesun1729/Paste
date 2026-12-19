import AppKit
import SwiftUI
import Carbon.HIToolbox

// MARK: - Theme

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var l10nKey: String { "theme.\(rawValue)" }
    var iconName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }
}

// MARK: - Hotkey model

struct Hotkey: Codable, Equatable {
    var keyCode: UInt32
    /// Carbon modifier mask (cmdKey, shiftKey, optionKey, controlKey).
    var modifiers: UInt32
    var keyLabel: String

    static let `default` = Hotkey(
        keyCode: 9,
        modifiers: UInt32(cmdKey | shiftKey),
        keyLabel: "V"
    )

    var display: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + keyLabel
    }

    var nsModifierFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if modifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if modifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if modifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return flags
    }

    static func isModifierKey(_ keyCode: UInt16) -> Bool {
        [54, 55, 56, 57, 58, 59, 60, 61, 62, 63].contains(keyCode)
    }

    static func from(event: NSEvent) -> Hotkey? {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard flags.contains(.command) || flags.contains(.option) || flags.contains(.control) else { return nil }
        var carbon: UInt32 = 0
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        return Hotkey(keyCode: UInt32(event.keyCode), modifiers: carbon, keyLabel: label(for: event))
    }

    static func label(for event: NSEvent) -> String {
        switch Int(event.keyCode) {
        case 36: return "↩"
        case 48: return "⇥"
        case 49: return "Space"
        case 51: return "⌫"
        case 117: return "⌦"
        case 53: return "⎋"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        case 115: return "↖"
        case 119: return "↘"
        case 116: return "⇞"
        case 121: return "⇟"
        case 122: return "F1"
        case 120: return "F2"
        case 99: return "F3"
        case 118: return "F4"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 100: return "F8"
        case 101: return "F9"
        case 109: return "F10"
        case 103: return "F11"
        case 111: return "F12"
        default:
            let chars = event.charactersIgnoringModifiers?.uppercased() ?? ""
            if !chars.isEmpty && chars.unicodeScalars.allSatisfy({ !$0.properties.isWhitespace }) {
                return chars
            }
            return "Key\(event.keyCode)"
        }
    }
}

// MARK: - App settings

final class AppSettings: ObservableObject {

    private enum Key {
        static let theme = "paste.settings.theme"
        static let language = "paste.settings.language"
        static let launchAtLogin = "paste.settings.launchAtLogin"
        static let hotkey = "paste.settings.hotkey"
        static let retentionDays = "paste.settings.retentionDays"
        static let maxItems = "paste.settings.maxItems"
        static let playSounds = "paste.settings.playSounds"
        static let autoPaste = "paste.settings.autoPaste"
        static let ignoreConfidential = "paste.settings.ignoreConfidential"
        static let pauseMonitoring = "paste.settings.pauseMonitoring"
        static let showNearMouse = "paste.settings.showNearMouse"
        static let viewMode = "paste.settings.viewMode"
    }

    @Published var theme: AppTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: Key.theme)
            applyTheme()
        }
    }

    @Published var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: Key.language) }
    }

    @Published var launchAtLogin: Bool {
        didSet { UserDefaults.standard.set(launchAtLogin, forKey: Key.launchAtLogin) }
    }

    @Published var hotkey: Hotkey {
        didSet {
            if let data = try? JSONEncoder().encode(hotkey) {
                UserDefaults.standard.set(data, forKey: Key.hotkey)
            }
        }
    }

    @Published var retentionDays: Int {
        didSet {
            UserDefaults.standard.set(retentionDays, forKey: Key.retentionDays)
            onDataPolicyChange?()
        }
    }

    @Published var maxItems: Int {
        didSet {
            UserDefaults.standard.set(maxItems, forKey: Key.maxItems)
            onDataPolicyChange?()
        }
    }

    @Published var playSounds: Bool {
        didSet { UserDefaults.standard.set(playSounds, forKey: Key.playSounds) }
    }

    @Published var autoPaste: Bool {
        didSet { UserDefaults.standard.set(autoPaste, forKey: Key.autoPaste) }
    }

    @Published var ignoreConfidential: Bool {
        didSet { UserDefaults.standard.set(ignoreConfidential, forKey: Key.ignoreConfidential) }
    }

    @Published var pauseMonitoring: Bool {
        didSet { UserDefaults.standard.set(pauseMonitoring, forKey: Key.pauseMonitoring) }
    }

    @Published var showNearMouse: Bool {
        didSet { UserDefaults.standard.set(showNearMouse, forKey: Key.showNearMouse) }
    }

    @Published var viewMode: ViewMode {
        didSet { UserDefaults.standard.set(viewMode.rawValue, forKey: Key.viewMode) }
    }

    // MARK: Callbacks wired by AppDelegate

    var onHotkeyChange: ((Hotkey) -> Bool)?
    var onDataPolicyChange: (() -> Void)?

    // MARK: Init (with migration from legacy keys)

    init() {
        let d = UserDefaults.standard

        if let raw = d.string(forKey: Key.theme), let value = AppTheme(rawValue: raw) {
            theme = value
        } else if d.object(forKey: "darkMode") != nil {
            theme = d.bool(forKey: "darkMode") ? .dark : .light
        } else {
            theme = .system
        }

        if let raw = d.string(forKey: Key.language), let value = AppLanguage(rawValue: raw) {
            language = value
        } else {
            language = .system
        }

        if d.object(forKey: Key.launchAtLogin) != nil {
            launchAtLogin = d.bool(forKey: Key.launchAtLogin)
        } else {
            launchAtLogin = false
        }

        if let data = d.data(forKey: Key.hotkey), let value = try? JSONDecoder().decode(Hotkey.self, from: data) {
            hotkey = value
        } else if let legacy = d.string(forKey: "hotkey")?.lowercased(), legacy.contains("shift"), legacy.contains("v"), legacy.contains("command") {
            hotkey = .default
        } else {
            hotkey = .default
        }

        if d.object(forKey: Key.retentionDays) != nil {
            let stored = d.integer(forKey: Key.retentionDays)
            retentionDays = (stored <= 0 || stored > 3650) ? 0 : stored
        } else if d.object(forKey: "retentionDays") != nil {
            let legacy = d.integer(forKey: "retentionDays")
            retentionDays = (legacy <= 0 || legacy > 3650) ? 0 : legacy
        } else {
            retentionDays = 30
        }

        if d.object(forKey: Key.maxItems) != nil {
            maxItems = max(50, d.integer(forKey: Key.maxItems))
        } else if d.object(forKey: "maxItems") != nil {
            maxItems = max(50, d.integer(forKey: "maxItems"))
        } else {
            maxItems = 1000
        }

        playSounds = d.object(forKey: Key.playSounds) != nil ? d.bool(forKey: Key.playSounds) : true
        autoPaste = d.object(forKey: Key.autoPaste) != nil ? d.bool(forKey: Key.autoPaste) : true
        ignoreConfidential = d.object(forKey: Key.ignoreConfidential) != nil ? d.bool(forKey: Key.ignoreConfidential) : true
        pauseMonitoring = d.object(forKey: Key.pauseMonitoring) != nil ? d.bool(forKey: Key.pauseMonitoring) : false
        showNearMouse = d.object(forKey: Key.showNearMouse) != nil ? d.bool(forKey: Key.showNearMouse) : false

        if let raw = d.string(forKey: Key.viewMode), let value = ViewMode(rawValue: raw) {
            viewMode = value
        } else {
            viewMode = .list
        }
    }

    // MARK: Theme

    func applyTheme() {
        switch theme {
        case .system:
            NSApp?.appearance = nil
        case .light:
            NSApp?.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
    }

    // MARK: Localization

    func t(_ key: String) -> String {
        L10n.string(key, language: language)
    }

    func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale.current, arguments: args)
    }

    // MARK: Derived

    func typeName(_ type: ClipboardType) -> String {
        t(type.l10nKey)
    }

    func filterTitle(_ filter: SidebarFilter) -> String {
        switch filter {
        case .all: return t("title.all")
        case .favorites: return t("title.favorites")
        case .pinned: return t("title.pinned")
        case .category(let category): return t(category.l10nKey)
        }
    }

    func filterIcon(_ filter: SidebarFilter) -> String {
        switch filter {
        case .all: return "tray.full"
        case .favorites: return "star.fill"
        case .pinned: return "pin.fill"
        case .category(let category): return category.iconName
        }
    }

    func filterTint(_ filter: SidebarFilter) -> Color {
        switch filter {
        case .all: return .accentColor
        case .favorites: return .yellow
        case .pinned: return .orange
        case .category(let category): return category.tint
        }
    }

    // MARK: Hotkey update

    /// Attempts to apply a new hotkey. Returns false when the shortcut is taken.
    @discardableResult
    func updateHotkey(_ new: Hotkey) -> Bool {
        if new == hotkey { return true }
        if let onHotkeyChange, !onHotkeyChange(new) {
            return false
        }
        hotkey = new
        return true
    }

    func resetHotkey() -> Bool {
        updateHotkey(.default)
    }
}
