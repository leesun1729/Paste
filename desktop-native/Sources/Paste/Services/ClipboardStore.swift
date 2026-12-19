import AppKit
import SwiftUI

struct DeletedRecord {
    let item: ClipboardItem
    let index: Int
}

struct BackupArchive: Codable {
    var version: Int
    var exportedAt: Date
    var items: [ClipboardItem]
    var images: [String: Data]
}

/// Primary state for clipboard history. Local-first, persisted to Application Support.
final class ClipboardStore: ObservableObject {

    private let settings: AppSettings

    @Published private(set) var items: [ClipboardItem] = []
    @Published var filter: SidebarFilter = .all {
        didSet { if oldValue != filter { fixSelection() } }
    }
    @Published var searchQuery: String = "" {
        didSet { if oldValue != searchQuery { fixSelection() } }
    }
    @Published var sort: SortOrder = .newest
    @Published var selectedItemID: UUID?

    // Popup state (separate from main window state)
    @Published var popupQuery: String = "" {
        didSet { if oldValue != popupQuery { popupIndex = 0 } }
    }
    @Published var popupIndex: Int = 0
    @Published var popupScrollNonce: Int = 0

    @Published private(set) var lastDeleted: DeletedRecord?
    @Published private(set) var isLoaded = false

    private var saveWorkItem: DispatchWorkItem?
    private let saveQueue = DispatchQueue(label: "com.paste.store.save", qos: .utility)

    init(settings: AppSettings) {
        self.settings = settings
    }

    // MARK: - Derived lists

    var filteredItems: [ClipboardItem] {
        var result: [ClipboardItem]
        switch filter {
        case .all:
            result = items
        case .favorites:
            result = items.filter(\.isFavorite)
        case .pinned:
            result = items.filter(\.isPinned)
        case .category(let category):
            result = items.filter { $0.type.category == category }
        }

        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            result = result.filter { $0.matches(query: q) }
        }
        return ordered(result)
    }

    var popupFilteredItems: [ClipboardItem] {
        let q = popupQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = q.isEmpty ? items : items.filter { $0.matches(query: q) }
        let pinned = base.filter(\.isPinned).sorted { $0.timestamp > $1.timestamp }
        let normal = base.filter { !$0.isPinned }.sorted { $0.timestamp > $1.timestamp }
        return pinned + normal
    }

    var popupSelectedItem: ClipboardItem? {
        let list = popupFilteredItems
        guard !list.isEmpty else { return nil }
        let index = min(max(popupIndex, 0), list.count - 1)
        return list[index]
    }

    var selectedItem: ClipboardItem? {
        guard let id = selectedItemID else { return nil }
        return items.first { $0.id == id }
    }

    private func ordered(_ list: [ClipboardItem]) -> [ClipboardItem] {
        let pinned = list.filter(\.isPinned).sorted(by: compare)
        let normal = list.filter { !$0.isPinned }.sorted(by: compare)
        return pinned + normal
    }

    private func compare(_ a: ClipboardItem, _ b: ClipboardItem) -> Bool {
        switch sort {
        case .newest:
            return a.timestamp > b.timestamp
        case .oldest:
            return a.timestamp < b.timestamp
        case .mostUsed:
            if a.useCount != b.useCount { return a.useCount > b.useCount }
            return a.timestamp > b.timestamp
        }
    }

    func count(for filter: SidebarFilter) -> Int {
        switch filter {
        case .all: return items.count
        case .favorites: return items.filter(\.isFavorite).count
        case .pinned: return items.filter(\.isPinned).count
        case .category(let category): return items.filter { $0.type.category == category }.count
        }
    }

    // MARK: - Selection

    func fixSelection() {
        let list = filteredItems
        if let id = selectedItemID, list.contains(where: { $0.id == id }) { return }
        selectedItemID = list.first?.id
    }

    func select(_ id: UUID?) {
        selectedItemID = id
    }

    func moveSelection(by delta: Int) {
        let list = filteredItems
        guard !list.isEmpty else {
            selectedItemID = nil
            return
        }
        if let id = selectedItemID, let idx = list.firstIndex(where: { $0.id == id }) {
            let next = min(max(idx + delta, 0), list.count - 1)
            selectedItemID = list[next].id
        } else {
            selectedItemID = delta >= 0 ? list.first?.id : list.last?.id
        }
    }

    func resetPopup() {
        popupQuery = ""
        popupIndex = 0
        popupScrollNonce = 0
    }

    func popupMove(by delta: Int) {
        let count = popupFilteredItems.count
        guard count > 0 else {
            popupIndex = 0
            return
        }
        popupIndex = min(max(popupIndex + delta, 0), count - 1)
        popupScrollNonce += 1
    }

    func popupClamp() {
        let count = popupFilteredItems.count
        if popupIndex >= count { popupIndex = max(0, count - 1) }
    }

    // MARK: - Recording new items

    func record(_ newItem: ClipboardItem) {
        if let idx = items.firstIndex(where: { $0.contentHash == newItem.contentHash }) {
            var existing = items[idx]
            existing.timestamp = newItem.timestamp
            existing.useCount += 1
            if let name = newItem.sourceAppName { existing.sourceAppName = name }
            if let bundleID = newItem.sourceAppBundleID { existing.sourceAppBundleID = bundleID }
            if let urls = newItem.fileURLs { existing.fileURLs = urls }
            items.remove(at: idx)
            items.insert(existing, at: 0)
            // The duplicate image file that was just saved is no longer needed
            if let newFile = newItem.imageFile, newFile != existing.imageFile {
                ImageStore.shared.delete(file: newFile)
            }
        } else {
            items.insert(newItem, at: 0)
            trimToMax()
        }
        fixSelection()
        scheduleSave()
    }

    // MARK: - Mutations

    func togglePin(_ id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isPinned.toggle()
        scheduleSave()
    }

    func toggleFavorite(_ id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isFavorite.toggle()
        scheduleSave()
    }

    /// Marks an item as used (pasted/copied) and moves it to the top.
    func markUsed(_ id: UUID, touchTimestamp: Bool = true) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].useCount += 1
        if touchTimestamp { items[idx].timestamp = Date() }
        scheduleSave()
    }

    @discardableResult
    func delete(_ item: ClipboardItem) -> Bool {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return false }
        let removed = items.remove(at: idx)
        lastDeleted = DeletedRecord(item: removed, index: idx)
        fixSelection()
        scheduleSave()
        return true
    }

    @discardableResult
    func undoDelete() -> ClipboardItem? {
        guard let record = lastDeleted else { return nil }
        lastDeleted = nil
        guard !items.contains(where: { $0.id == record.item.id }) else { return nil }
        let idx = min(max(record.index, 0), items.count)
        items.insert(record.item, at: idx)
        fixSelection()
        scheduleSave()
        return record.item
    }

    func clearAll() {
        items = []
        lastDeleted = nil
        selectedItemID = nil
        ImageStore.shared.deleteAll()
        scheduleSave()
    }

    // MARK: - Retention & limits

    func applyRetention() {
        let days = settings.retentionDays
        guard days > 0 else { return }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        let expiredIDs = Set(items.filter { !$0.isPinned && !$0.isFavorite && $0.timestamp < cutoff }.map(\.id))
        guard !expiredIDs.isEmpty else { return }
        items.removeAll { expiredIDs.contains($0.id) }
        fixSelection()
        scheduleSave()
    }

    func trimToMax() {
        let maxCount = max(50, settings.maxItems)
        guard items.count > maxCount else { return }
        var overflow = items.count - maxCount
        var removeIDs = Set<UUID>()

        // Oldest non-pinned items first, favorites kept longer than regular ones
        let candidates = items.filter { !$0.isPinned }.sorted { a, b in
            if a.isFavorite != b.isFavorite { return !a.isFavorite }
            return a.timestamp < b.timestamp
        }
        for item in candidates where overflow > 0 {
            removeIDs.insert(item.id)
            overflow -= 1
        }
        if overflow > 0 {
            let pinnedOldest = items.filter(\.isPinned).sorted { $0.timestamp < $1.timestamp }
            for item in pinnedOldest where overflow > 0 {
                removeIDs.insert(item.id)
                overflow -= 1
            }
        }
        guard !removeIDs.isEmpty else { return }
        items.removeAll { removeIDs.contains($0.id) }
        fixSelection()
        scheduleSave()
    }

    // MARK: - Persistence

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let snapshot = items
        let work = DispatchWorkItem { [weak self] in
            self?.encodeAndWrite(snapshot)
        }
        saveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func encodeAndWrite(_ snapshot: [ClipboardItem]) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        saveQueue.async {
            try? data.write(to: StoragePaths.itemsFile, options: .atomic)
        }
    }

    /// Synchronous save — call on termination.
    func flushSave() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: StoragePaths.itemsFile, options: .atomic)
        }
    }

    func load() {
        migrateLegacyIfNeeded()

        if let data = try? Data(contentsOf: StoragePaths.itemsFile),
           let decoded = try? JSONDecoder().decode([ClipboardItem].self, from: data) {
            items = decoded.sorted { $0.timestamp > $1.timestamp }
        }

        ImageStore.shared.pruneOrphans(keeping: Set(items.compactMap(\.imageFile)))
        applyRetention()
        trimToMax()
        fixSelection()
        isLoaded = true
    }

    private func migrateLegacyIfNeeded() {
        let defaults = UserDefaults.standard
        guard !FileManager.default.fileExists(atPath: StoragePaths.itemsFile.path),
              let data = defaults.data(forKey: "paste-clipboard-items"),
              let legacy = try? JSONDecoder().decode([LegacyClipboardItem].self, from: data),
              !legacy.isEmpty else { return }

        var migrated: [ClipboardItem] = []
        for old in legacy {
            if let imageData = old.imageData, let saved = ImageStore.shared.save(legacyData: imageData) {
                migrated.append(ClipboardItem(
                    id: old.id,
                    content: "",
                    type: .image,
                    contentHash: saved.hash,
                    imageFile: saved.file,
                    imageWidth: saved.width,
                    imageHeight: saved.height,
                    imageByteCount: saved.byteCount,
                    sourceAppName: old.sourceAppName,
                    sourceAppBundleID: old.sourceApp,
                    timestamp: old.timestamp,
                    isPinned: old.isPinned,
                    isFavorite: old.isFavorite,
                    useCount: old.useCount
                ))
            } else if !old.content.isEmpty {
                let type = ClipboardType(rawValue: old.type) ?? ContentDetector.detectType(old.content)
                migrated.append(ClipboardItem(
                    id: old.id,
                    content: old.content,
                    type: type,
                    sourceAppName: old.sourceAppName,
                    sourceAppBundleID: old.sourceApp,
                    timestamp: old.timestamp,
                    isPinned: old.isPinned,
                    isFavorite: old.isFavorite,
                    useCount: old.useCount
                ))
            }
        }

        items = migrated.sorted { $0.timestamp > $1.timestamp }
        defaults.removeObject(forKey: "paste-clipboard-items")
        flushSave()
    }

    // MARK: - Backup

    func makeBackup() -> BackupArchive {
        var images: [String: Data] = [:]
        for item in items {
            if let file = item.imageFile, images[file] == nil, let data = ImageStore.shared.data(for: file) {
                images[file] = data
            }
        }
        return BackupArchive(version: 1, exportedAt: Date(), items: items, images: images)
    }

    /// Imports an archive and returns the number of newly added items.
    func importBackup(_ archive: BackupArchive) -> Int {
        for (file, data) in archive.images where !ImageStore.shared.exists(file) {
            _ = ImageStore.shared.writeImportedImage(fileName: file, data: data)
        }

        var existingHashes = Set(items.map(\.contentHash))
        var added = 0
        for var item in archive.items {
            if let file = item.imageFile, !ImageStore.shared.exists(file) {
                if let data = archive.images[file] {
                    _ = ImageStore.shared.writeImportedImage(fileName: file, data: data)
                } else {
                    continue
                }
            }
            guard !existingHashes.contains(item.contentHash) else { continue }
            existingHashes.insert(item.contentHash)
            if item.useCount < 1 { item.useCount = 1 }
            items.append(item)
            added += 1
        }

        if added > 0 {
            items.sort { $0.timestamp > $1.timestamp }
            trimToMax()
            fixSelection()
            scheduleSave()
        }
        return added
    }
}
