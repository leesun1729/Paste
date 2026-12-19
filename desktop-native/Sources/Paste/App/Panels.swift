import AppKit
import SwiftUI

// MARK: - Panel subclasses

/// Borderless panel used for the main window. Can become key so the search field works.
final class MainPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Borderless panel used for the Quick Paste popup.
final class PopupPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - Main commands

enum MainCommand {
    case focusSearch
    case openSettings
    case copySelected
    case deleteSelected
    case selectUp
    case selectDown
    case escape
}

// MARK: - Main window controller

final class MainWindowController: NSWindowController {

    var onCommand: ((MainCommand) -> Void)?
    private var keyMonitor: Any?
    private var isShowing = false

    init(store: ClipboardStore, settings: AppSettings, toast: ToastCenter, permissions: PermissionState, actions: AppActions) {
        let panel = MainPanel(
            contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.minSize = NSSize(width: 860, height: 560)
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow

        // Restore synchronously first so we can validate the frame before enabling autosave
        // (setFrameAutosaveName alone restores lazily when the window is first ordered front).
        let restored = panel.setFrameUsingName("PasteMainWindow")
        panel.setFrameAutosaveName("PasteMainWindow")
        if !restored || panel.frame.width < 860 || panel.frame.height < 560 || !Self.isFrameOnScreen(panel.frame) {
            panel.setContentSize(NSSize(width: 1100, height: 700))
            panel.center()
            panel.saveFrame(usingName: "PasteMainWindow")
        }

        let root = MainView()
            .environmentObject(store)
            .environmentObject(settings)
            .environmentObject(toast)
            .environmentObject(permissions)
            .environmentObject(actions)

        let bounds = panel.contentView?.bounds ?? NSRect(x: 0, y: 0, width: 1100, height: 700)
        let hosting = NSHostingView(rootView: root)
        hosting.frame = bounds
        hosting.autoresizingMask = [.width, .height]
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = 22
        hosting.layer?.masksToBounds = true
        panel.contentView = hosting

        super.init(window: panel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Show / hide

    /// A restored frame can point off-screen after a display layout change, so require a
    /// meaningful part of the window to intersect some screen's visible area.
    private static func isFrameOnScreen(_ frame: NSRect) -> Bool {
        NSScreen.screens.contains { screen in
            let overlap = screen.visibleFrame.intersection(frame)
            return overlap.width >= 240 && overlap.height >= 120
        }
    }

    func show() {
        guard let panel = window as? MainPanel else { return }
        if !Self.isFrameOnScreen(panel.frame) {
            panel.setContentSize(NSSize(width: 1100, height: 700))
            panel.center()
            panel.saveFrame(usingName: "PasteMainWindow")
        }
        isShowing = true
        NSApp.activate(ignoringOtherApps: true)
        if !panel.isVisible {
            panel.alphaValue = 0
        }
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
        DispatchQueue.main.async {
            panel.orderFrontRegardless()
        }
        installKeyMonitor()
    }

    func hide() {
        guard let panel = window else { return }
        isShowing = false
        removeKeyMonitor()
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, !self.isShowing else { return }
            panel.orderOut(nil)
            panel.alphaValue = 1
        })
    }

    // MARK: Key handling

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let panel = self.window, panel.isVisible, panel.isKeyWindow else { return event }
            return self.handle(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func handle(_ event: NSEvent) -> Bool {
        let keyCode = Int(event.keyCode)
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let isEditing = window?.firstResponder is NSTextView
        let cmdOnly = flags == [.command]

        if cmdOnly, let chars = event.charactersIgnoringModifiers?.lowercased() {
            switch chars {
            case "f":
                onCommand?(.focusSearch)
                return true
            case ",":
                onCommand?(.openSettings)
                return true
            case "c":
                if !isEditing {
                    onCommand?(.copySelected)
                    return true
                }
            case "w":
                NotificationCenter.default.post(name: .hideMainWindow, object: nil)
                return true
            case "q":
                NSApp.terminate(nil)
                return true
            default:
                break
            }
        }

        switch keyCode {
        case 126: // Up arrow
            onCommand?(.selectUp)
            return true
        case 125: // Down arrow
            onCommand?(.selectDown)
            return true
        case 36, 76: // Return / keypad enter
            onCommand?(.copySelected)
            return true
        case 51, 117: // Delete / forward delete
            if !isEditing {
                onCommand?(.deleteSelected)
                return true
            }
        case 53: // Escape
            onCommand?(.escape)
            return true
        default:
            break
        }
        return false
    }
}

// MARK: - Popup window controller

final class PopupWindowController: NSWindowController {

    private let store: ClipboardStore
    private let settings: AppSettings
    private let actions: AppActions

    private var keyMonitor: Any?
    private var clickMonitor: Any?
    private var isShowing = false
    private var previousFrontApp: NSRunningApplication?

    init(store: ClipboardStore, settings: AppSettings, toast: ToastCenter, permissions: PermissionState, actions: AppActions) {
        self.store = store
        self.settings = settings
        self.actions = actions

        let panel = PopupPanel(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 560),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .utilityWindow

        let root = PopupView()
            .environmentObject(store)
            .environmentObject(settings)
            .environmentObject(toast)
            .environmentObject(permissions)
            .environmentObject(actions)

        let bounds = panel.contentView?.bounds ?? NSRect(x: 0, y: 0, width: 640, height: 560)
        let hosting = NSHostingView(rootView: root)
        hosting.frame = bounds
        hosting.autoresizingMask = [.width, .height]
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = 24
        hosting.layer?.masksToBounds = true
        panel.contentView = hosting

        super.init(window: panel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Show / hide

    func show() {
        guard let panel = window as? PopupPanel else { return }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }

        let width: CGFloat = 640
        let height: CGFloat = 560
        let visible = screen.visibleFrame
        let mouse = NSEvent.mouseLocation

        let centerX = settings.showNearMouse ? mouse.x : visible.midX
        let x = min(max(centerX - width / 2, visible.minX + 12), visible.maxX - width - 12)

        var topY = visible.maxY - 26
        if settings.showNearMouse {
            let belowCursor = mouse.y - 14
            if belowCursor - height >= visible.minY + 12 {
                topY = belowCursor
            } else {
                topY = min(visible.maxY - 12, mouse.y + height)
            }
        }
        let endFrame = NSRect(x: x, y: topY - height, width: width, height: height)
        var startFrame = endFrame
        startFrame.origin.y += 14

        previousFrontApp = NSWorkspace.shared.frontmostApplication
        store.resetPopup()
        isShowing = true

        panel.setFrame(startFrame, display: false)
        panel.alphaValue = 0
        panel.orderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(endFrame, display: true)
            panel.animator().alphaValue = 1
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            guard let self, self.isShowing else { return }
            panel.makeKey()
            NotificationCenter.default.post(name: .popupDidShow, object: nil)
        }

        if settings.playSounds {
            SoundPlayer.playPop()
        }
        installMonitors()
    }

    /// - Parameter reactivate: return focus to the app that was active before the popup opened.
    func hide(reactivate: Bool = true) {
        guard let panel = window else { return }
        guard isShowing || panel.isVisible else { return }
        isShowing = false
        removeMonitors()
        NotificationCenter.default.post(name: .popupDidHide, object: nil)

        var endFrame = panel.frame
        endFrame.origin.y += 10

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(endFrame, display: true)
        }, completionHandler: { [weak self] in
            guard let self, !self.isShowing else { return }
            panel.orderOut(nil)
            panel.alphaValue = 1
        })

        if reactivate, let app = previousFrontApp,
           !app.isTerminated,
           app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            app.activate(options: [])
        }
    }

    // MARK: Monitors

    private func installMonitors() {
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let panel = self.window, panel.isVisible, panel.isKeyWindow else { return event }
                return self.handleKey(event) ? nil : event
            }
        }
        if clickMonitor == nil {
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                guard let self, let panel = self.window, panel.isVisible else { return }
                if !panel.frame.contains(NSEvent.mouseLocation) {
                    self.hide(reactivate: true)
                }
            }
        }
    }

    private func removeMonitors() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
            self.clickMonitor = nil
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let keyCode = Int(event.keyCode)
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let optionOnly = flags == [.option]
        let commandOnly = flags == [.command]

        switch keyCode {
        case 126: // Up
            store.popupMove(by: -1)
            return true
        case 125: // Down
            store.popupMove(by: 1)
            return true
        case 36, 76: // Return
            if let item = store.popupSelectedItem {
                if optionOnly {
                    actions.copy(item, showToast: false)
                    hide(reactivate: true)
                } else {
                    actions.paste(item)
                }
            }
            return true
        case 53: // Escape
            hide(reactivate: true)
            return true
        default:
            break
        }

        if commandOnly, event.charactersIgnoringModifiers?.lowercased() == "p" {
            if let item = store.popupSelectedItem {
                store.togglePin(item.id)
            }
            return true
        }
        return false
    }
}
