import AppKit

/// Writes items to the pasteboard and simulates ⌘V in the previously active app.
final class PasteService {
    weak var monitor: ClipboardMonitor?
    var lastExternalApp: NSRunningApplication?
    /// Called right before activating the target app (hides main window / popup).
    var onHidePanels: (() -> Void)?

    private var activationObserver: NSObjectProtocol?
    private var pendingToken = UUID()

    // MARK: - Pasteboard writing

    func writeToPasteboard(_ item: ClipboardItem) {
        let pb = NSPasteboard.general
        pb.clearContents()

        switch item.type {
        case .image:
            if let file = item.imageFile, let image = ImageStore.shared.image(for: file) {
                pb.writeObjects([image])
            } else if !item.content.isEmpty {
                pb.setString(item.content, forType: .string)
            }
        case .file:
            let paths = item.fileURLs ?? item.content.components(separatedBy: "\n").filter { !$0.isEmpty }
            let urls = paths.map { URL(fileURLWithPath: $0) as NSURL }
            if !urls.isEmpty {
                pb.writeObjects(urls)
            } else if !item.content.isEmpty {
                pb.setString(item.content, forType: .string)
            }
        default:
            pb.setString(item.content, forType: .string)
        }
        monitor?.syncChangeCount()
    }

    // MARK: - Copy / Paste

    func copy(_ item: ClipboardItem) {
        writeToPasteboard(item)
    }

    /// Writes the item to the pasteboard, hides panels and (when auto paste is enabled + Accessibility is granted)
    /// re-activates the previous app and simulates ⌘V.
    /// - Returns: true when the simulated paste was dispatched.
    @discardableResult
    func paste(_ item: ClipboardItem, autoPaste: Bool) -> Bool {
        writeToPasteboard(item)
        onHidePanels?()

        guard autoPaste, Permissions.isAccessibilityTrusted else {
            reactivatePrevious()
            return false
        }
        guard let target = lastExternalApp,
              !target.isTerminated,
              target.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            reactivatePrevious()
            return false
        }

        target.activate(options: [])
        waitForActivationAndPaste(target)
        return true
    }

    private func reactivatePrevious() {
        guard let target = lastExternalApp,
              !target.isTerminated,
              target.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        target.activate(options: [])
    }

    private func waitForActivationAndPaste(_ target: NSRunningApplication) {
        let token = UUID()
        pendingToken = token

        if let obs = activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            activationObserver = nil
        }

        var fired = false
        let fire: () -> Void = { [weak self] in
            guard let self, self.pendingToken == token, !fired else { return }
            fired = true
            if let obs = self.activationObserver {
                NSWorkspace.shared.notificationCenter.removeObserver(obs)
                self.activationObserver = nil
            }
            self.simulateCommandV()
        }

        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.processIdentifier == target.processIdentifier else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: fire)
        }

        // Fallback if the activation notification never arrives
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: fire)
    }

    private func simulateCommandV() {
        let source = CGEventSource(stateID: .hidSystemState)
        let vKey: CGKeyCode = 0x09
        if let down = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true) {
            down.flags = .maskCommand
            down.post(tap: .cghidEventTap)
        }
        if let up = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false) {
            up.flags = .maskCommand
            up.post(tap: .cghidEventTap)
        }
    }
}
