import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// High level user actions shared by all views and window controllers.
final class AppActions: ObservableObject {
    let store: ClipboardStore
    let settings: AppSettings
    let toast: ToastCenter
    let pasteService: PasteService
    let permissions: PermissionState

    var onShowMain: (() -> Void)?
    var onShowPopup: (() -> Void)?
    var onHideMain: (() -> Void)?
    var onHidePopup: (() -> Void)?

    init(store: ClipboardStore, settings: AppSettings, toast: ToastCenter, pasteService: PasteService, permissions: PermissionState) {
        self.store = store
        self.settings = settings
        self.toast = toast
        self.pasteService = pasteService
        self.permissions = permissions
    }

    // MARK: - Copy / Paste

    func copy(_ item: ClipboardItem, showToast: Bool = true) {
        pasteService.copy(item)
        store.markUsed(item.id)
        if showToast {
            toast.show(settings.t("toast.copied"), icon: "doc.on.doc.fill")
        }
    }

    /// Pastes the item into the previously active app (or copies it when auto paste is off).
    @discardableResult
    func paste(_ item: ClipboardItem) -> Bool {
        store.markUsed(item.id)
        let simulated = pasteService.paste(item, autoPaste: settings.autoPaste)
        if !simulated {
            if !settings.autoPaste {
                toast.show(settings.t("toast.copied"), icon: "doc.on.doc.fill")
            } else if !permissions.accessibilityTrusted {
                toast.show(settings.t("toast.copiedNoAX"), icon: "info.circle.fill")
            } else {
                toast.show(settings.t("toast.copied"), icon: "doc.on.doc.fill")
            }
        }
        return simulated
    }

    func copySelected() {
        guard let item = store.selectedItem ?? store.filteredItems.first else { return }
        copy(item)
    }

    func deleteSelected() {
        guard let item = store.selectedItem else { return }
        delete(item)
    }

    // MARK: - Delete / Undo / Clear

    func delete(_ item: ClipboardItem) {
        guard store.delete(item) else { return }
        let message = settings.t("toast.deleted")
        let undoTitle = settings.t("action.undo")
        toast.show(message, icon: "trash.fill", actionTitle: undoTitle) { [weak self] in
            self?.store.undoDelete()
        }
    }

    func clearAllData() {
        store.clearAll()
        toast.show(settings.t("toast.allCleared"), icon: "trash.fill")
    }

    // MARK: - Pin / Favorite

    func togglePin(_ item: ClipboardItem) {
        store.togglePin(item.id)
    }

    func toggleFavorite(_ item: ClipboardItem) {
        store.toggleFavorite(item.id)
    }

    // MARK: - Opening things

    func openURL(_ item: ClipboardItem) {
        var s = item.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.lowercased().hasPrefix("http") && !s.lowercased().hasPrefix("ftp") {
            s = "https://" + s
        }
        if let url = URL(string: s) {
            NSWorkspace.shared.open(url)
        }
    }

    func composeEmail(_ item: ClipboardItem) {
        let s = item.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: "mailto:" + s) {
            NSWorkspace.shared.open(url)
        }
    }

    func revealFiles(_ item: ClipboardItem) {
        let urls = (item.fileURLs ?? item.content.components(separatedBy: "\n"))
            .filter { !$0.isEmpty }
            .map { URL(fileURLWithPath: $0) }
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    func revealImage(_ item: ClipboardItem) {
        guard let file = item.imageFile else { return }
        NSWorkspace.shared.activateFileViewerSelecting([ImageStore.shared.url(for: file)])
    }

    func revealStorage() {
        NSWorkspace.shared.activateFileViewerSelecting([StoragePaths.root])
    }

    // MARK: - Monitoring

    func togglePauseMonitoring() {
        settings.pauseMonitoring.toggle()
    }

    // MARK: - Backup export / import

    func exportBackup() {
        let panel = NSSavePanel()
        panel.title = settings.t("settings.export")
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "Paste Backup \(formatter.string(from: Date())).json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let archive = store.makeBackup()
            let data = try JSONEncoder().encode(archive)
            try data.write(to: url, options: .atomic)
            toast.show(settings.t("toast.exported"), icon: "square.and.arrow.up.fill")
        } catch {
            toast.show(settings.t("toast.exportFailed"), icon: "exclamationmark.triangle.fill")
        }
    }

    func importBackup() {
        let panel = NSOpenPanel()
        panel.title = settings.t("settings.import")
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Data(contentsOf: url)
            let archive = try JSONDecoder().decode(BackupArchive.self, from: data)
            let added = store.importBackup(archive)
            if added > 0 {
                toast.show(settings.f("toast.imported", added), icon: "square.and.arrow.down.fill")
            } else {
                toast.show(settings.t("toast.upToDate"), icon: "checkmark.circle.fill")
            }
        } catch {
            toast.show(settings.t("toast.importFailed"), icon: "exclamationmark.triangle.fill")
        }
    }

    // MARK: - Uninstall

    func uninstallApp() {
        let alert = NSAlert()
        alert.messageText = settings.t("settings.uninstall.confirmTitle")
        alert.informativeText = settings.t("settings.uninstall.confirmDesc")
        alert.alertStyle = .critical
        alert.addButton(withTitle: settings.t("settings.uninstall.button"))
        alert.addButton(withTitle: settings.t("settings.cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let defaults = UserDefaults.standard
        if let bundleID = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: bundleID)
        }
        defaults.synchronize()

        store.clearAll()
        store.flushSave()
        try? FileManager.default.removeItem(at: StoragePaths.root)

        let appURL = Bundle.main.bundleURL
        if appURL.path.hasSuffix(".app") {
            NSWorkspace.shared.recycle([appURL]) { _, _ in
                DispatchQueue.main.async { NSApp.terminate(nil) }
            }
        } else {
            NSApp.terminate(nil)
        }
    }

    func quit() {
        NSApp.terminate(nil)
    }
}
