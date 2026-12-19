import AppKit
import SwiftUI
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate {

    private let settings: AppSettings
    private let store: ClipboardStore
    private let toast: ToastCenter
    private let permissions: PermissionState
    private let pasteService: PasteService
    private let hotkeyManager = HotkeyManager()
    private let actions: AppActions

    private var monitor: ClipboardMonitor!
    private var statusItem: NSStatusItem?
    private var mainWindowController: MainWindowController?
    private var popupWindowController: PopupWindowController?
    private var lastExternalApp: NSRunningApplication?
    private var workspaceObserver: NSObjectProtocol?
    private var hotkeyRetryCount = 0

    override init() {
        let settings = AppSettings()
        let store = ClipboardStore(settings: settings)
        let toast = ToastCenter()
        let permissions = PermissionState()
        let pasteService = PasteService()

        self.settings = settings
        self.store = store
        self.toast = toast
        self.permissions = permissions
        self.pasteService = pasteService
        self.actions = AppActions(
            store: store,
            settings: settings,
            toast: toast,
            pasteService: pasteService,
            permissions: permissions
        )

        super.init()
    }

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        settings.applyTheme()

        // Reflect the real login item status
        let launchEnabled = LaunchAtLogin.isEnabled
        if settings.launchAtLogin != launchEnabled {
            settings.launchAtLogin = launchEnabled
        }

        store.load()

        // Wire settings callbacks
        settings.onHotkeyChange = { [weak self] hotkey in
            self?.hotkeyManager.register(hotkey) ?? false
        }
        settings.onDataPolicyChange = { [weak self] in
            self?.store.applyRetention()
            self?.store.trimToMax()
        }

        // Clipboard monitor
        monitor = ClipboardMonitor(store: store, settings: settings)
        pasteService.monitor = monitor
        monitor.start()

        // Global hotkey
        hotkeyManager.onPress = { [weak self] in
            self?.togglePopup()
        }
        registerHotkeyWithFallback()

        // Track last external app for pasting
        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastExternalApp = front
            pasteService.lastExternalApp = front
        }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            if app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                self?.lastExternalApp = app
                self?.pasteService.lastExternalApp = app
            }
        }

        // Actions callbacks
        actions.onShowMain = { [weak self] in self?.showMainWindow() }
        actions.onShowPopup = { [weak self] in self?.showPopup() }
        actions.onHideMain = { [weak self] in self?.hideMainWindow() }
        actions.onHidePopup = { [weak self] in self?.popupWindowController?.hide(reactivate: false) }

        pasteService.onHidePanels = { [weak self] in
            self?.hideMainWindow()
            self?.popupWindowController?.hide(reactivate: false)
        }

        setupStatusBar()

        NotificationCenter.default.addObserver(
            forName: .hideMainWindow, object: nil, queue: .main
        ) { [weak self] _ in
            self?.hideMainWindow()
        }

        // Show the main window on the very first launch
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "paste.hasLaunchedBefore") {
            defaults.set(true, forKey: "paste.hasLaunchedBefore")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.showMainWindow()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.flushSave()
        hotkeyManager.unregister()
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
            self.workspaceObserver = nil
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Clicking the app in Finder / Spotlight / `open` re-opens the main window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return true
    }

    // MARK: - Hotkey registration

    private func registerHotkeyWithFallback() {
        if hotkeyManager.register(settings.hotkey) {
            hotkeyRetryCount = 0
            return
        }
        // Saved shortcut unavailable — fall back to the default one
        if settings.hotkey != .default, hotkeyManager.register(.default) {
            settings.hotkey = .default
            hotkeyRetryCount = 0
            return
        }
        // Retry a few times: e.g. the shortcut may be briefly held by another instance
        guard hotkeyRetryCount < 15 else { return }
        hotkeyRetryCount += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.registerHotkeyWithFallback()
        }
    }

    // MARK: - Status bar

    private func setupStatusBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            if let icon = loadStatusIcon() {
                icon.isTemplate = true
                // The PNG is rendered at 36 px for a crisp 18 pt glyph on Retina displays.
                icon.size = NSSize(width: 18, height: 18)
                button.image = icon
            } else if let symbol = NSImage(systemSymbolName: "paperclip", accessibilityDescription: "Paste") {
                symbol.isTemplate = true
                button.image = symbol
            }
            button.imageScaling = .scaleProportionallyDown
            button.toolTip = "Paste"
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
    }

    private func loadStatusIcon() -> NSImage? {
        if let url = Bundle.main.url(forResource: "StatusBarIcon", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        if let image = NSImage(named: "StatusBarIcon") {
            return image
        }
        return nil
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp
            || (event?.modifierFlags.contains(.control) ?? false)
        if isRightClick {
            showStatusMenu()
        } else {
            toggleMainWindow()
        }
    }

    private func showStatusMenu() {
        let menu = buildStatusMenu()
        if let button = statusItem?.button {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 6), in: button)
        }
    }

    private func buildStatusMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let show = NSMenuItem(title: settings.t("menu.show"), action: #selector(menuShowMain), keyEquivalent: "")
        show.target = self
        show.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        menu.addItem(show)

        let quick = NSMenuItem(title: settings.t("menu.quickPaste"), action: #selector(menuQuickPaste), keyEquivalent: "")
        quick.target = self
        quick.image = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)
        menu.addItem(quick)

        let pause = NSMenuItem(title: settings.t("menu.pause"), action: #selector(menuTogglePause), keyEquivalent: "")
        pause.target = self
        pause.state = settings.pauseMonitoring ? .on : .off
        menu.addItem(pause)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: settings.t("menu.settings"), action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: settings.t("menu.quit"), action: #selector(menuQuit), keyEquivalent: "q")
        quit.keyEquivalentModifierMask = [.command]
        quit.target = self
        menu.addItem(quit)

        return menu
    }

    @objc private func menuShowMain() { showMainWindow() }
    @objc private func menuQuickPaste() { showPopup() }
    @objc private func menuTogglePause() { settings.pauseMonitoring.toggle() }
    @objc private func menuOpenSettings() {
        showMainWindow()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            NotificationCenter.default.post(name: .openMainSettings, object: nil)
        }
    }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    // MARK: - Main window

    func showMainWindow() {
        if mainWindowController == nil {
            let controller = MainWindowController(
                store: store,
                settings: settings,
                toast: toast,
                permissions: permissions,
                actions: actions
            )
            controller.onCommand = { [weak self] command in
                self?.handleMainCommand(command)
            }
            mainWindowController = controller
        }
        mainWindowController?.show()
    }

    private func hideMainWindow() {
        mainWindowController?.hide()
    }

    func toggleMainWindow() {
        if mainWindowController?.window?.isVisible == true {
            hideMainWindow()
        } else {
            showMainWindow()
        }
    }

    // MARK: - Popup

    func showPopup() {
        if popupWindowController == nil {
            popupWindowController = PopupWindowController(
                store: store,
                settings: settings,
                toast: toast,
                permissions: permissions,
                actions: actions
            )
        }
        popupWindowController?.show()
    }

    func togglePopup() {
        if popupWindowController?.window?.isVisible == true {
            popupWindowController?.hide(reactivate: true)
        } else {
            showPopup()
        }
    }

    // MARK: - Main window commands

    private func handleMainCommand(_ command: MainCommand) {
        switch command {
        case .focusSearch:
            NotificationCenter.default.post(name: .focusMainSearch, object: nil)
        case .openSettings:
            NotificationCenter.default.post(name: .openMainSettings, object: nil)
        case .copySelected:
            actions.copySelected()
        case .deleteSelected:
            actions.deleteSelected()
        case .selectUp:
            store.moveSelection(by: -1)
            NotificationCenter.default.post(name: .blurMainSearch, object: nil)
            mainWindowController?.window?.makeFirstResponder(nil)
        case .selectDown:
            store.moveSelection(by: 1)
            NotificationCenter.default.post(name: .blurMainSearch, object: nil)
            mainWindowController?.window?.makeFirstResponder(nil)
        case .escape:
            NotificationCenter.default.post(name: .mainEscape, object: nil)
        }
    }
}
