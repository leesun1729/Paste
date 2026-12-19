import AppKit
import ApplicationServices
import ServiceManagement

// MARK: - Accessibility permissions

enum Permissions {
    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        openAccessibilitySettings()
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Publishes the current Accessibility trust state and refreshes automatically.
final class PermissionState: ObservableObject {
    @Published private(set) var accessibilityTrusted: Bool = Permissions.isAccessibilityTrusted
    private var timer: Timer?
    private var activationObserver: NSObjectProtocol?

    init() {
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t

        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    deinit {
        timer?.invalidate()
        if let activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
        }
    }

    func refresh() {
        let trusted = Permissions.isAccessibilityTrusted
        if trusted != accessibilityTrusted {
            accessibilityTrusted = trusted
        }
    }

    func requestAccess() {
        Permissions.requestAccessibility()
    }
}

// MARK: - Launch at login

enum LaunchAtLogin {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    static func set(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Sounds

enum SoundPlayer {
    static func playPop() {
        if let sound = NSSound(named: NSSound.Name("Pop")) {
            sound.stop()
            sound.play()
        }
    }

    static func playTink() {
        if let sound = NSSound(named: NSSound.Name("Tink")) {
            sound.stop()
            sound.play()
        }
    }
}
