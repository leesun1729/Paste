import SwiftUI
import CryptoKit

// MARK: - Clipboard type

enum ClipboardType: String, Codable, CaseIterable, Identifiable, Hashable {
    case text, code, url, email, phone, json, color, markdown, html, image, file

    var id: String { rawValue }

    /// Localization key for the human readable type name.
    var l10nKey: String { "type.\(rawValue)" }

    var iconName: String {
        switch self {
        case .text: return "doc.text"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .url: return "link"
        case .email: return "envelope"
        case .phone: return "phone"
        case .json: return "curlybraces"
        case .color: return "paintpalette"
        case .markdown: return "textformat"
        case .html: return "globe"
        case .image: return "photo"
        case .file: return "folder"
        }
    }

    var tint: Color {
        switch self {
        case .text: return .blue
        case .code: return .green
        case .url: return .orange
        case .email: return .pink
        case .phone: return .teal
        case .json: return .yellow
        case .color: return .purple
        case .markdown: return .indigo
        case .html: return .red
        case .image: return .cyan
        case .file: return .brown
        }
    }

    var category: ClipboardCategory {
        switch self {
        case .text, .markdown, .html, .phone: return .text
        case .code: return .code
        case .url: return .url
        case .email: return .email
        case .json: return .json
        case .color: return .color
        case .image: return .image
        case .file: return .file
        }
    }
}

// MARK: - Sidebar categories

enum ClipboardCategory: String, CaseIterable, Identifiable, Hashable {
    case text, code, url, email, json, color, image, file

    var id: String { rawValue }

    var l10nKey: String { "sidebar.\(rawValue)" }

    var iconName: String {
        switch self {
        case .text: return "doc.text"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .url: return "link"
        case .email: return "envelope"
        case .json: return "curlybraces"
        case .color: return "paintpalette"
        case .image: return "photo"
        case .file: return "folder"
        }
    }

    var tint: Color {
        switch self {
        case .text: return .blue
        case .code: return .green
        case .url: return .orange
        case .email: return .pink
        case .json: return .yellow
        case .color: return .purple
        case .image: return .cyan
        case .file: return .brown
        }
    }

    func matches(_ type: ClipboardType) -> Bool {
        type.category == self
    }
}

// MARK: - Filters / sorting / view mode

enum SidebarFilter: Hashable {
    case all
    case favorites
    case pinned
    case category(ClipboardCategory)
}

enum SortOrder: String, CaseIterable, Identifiable {
    case newest, oldest, mostUsed
    var id: String { rawValue }
    var l10nKey: String { "sort.\(rawValue)" }
    var iconName: String {
        switch self {
        case .newest: return "arrow.down"
        case .oldest: return "arrow.up"
        case .mostUsed: return "flame"
        }
    }
}

enum ViewMode: String, CaseIterable, Identifiable {
    case list, grid
    var id: String { rawValue }
}

// MARK: - Clipboard item

struct ClipboardItem: Identifiable, Codable, Hashable {
    let id: UUID
    var content: String
    var type: ClipboardType
    var contentHash: String
    var imageFile: String?
    var imageWidth: Int?
    var imageHeight: Int?
    var imageByteCount: Int?
    var fileURLs: [String]?
    var sourceAppName: String?
    var sourceAppBundleID: String?
    var timestamp: Date
    var isPinned: Bool
    var isFavorite: Bool
    var useCount: Int

    init(
        id: UUID = UUID(),
        content: String,
        type: ClipboardType,
        contentHash: String? = nil,
        imageFile: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        imageByteCount: Int? = nil,
        fileURLs: [String]? = nil,
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil,
        timestamp: Date = Date(),
        isPinned: Bool = false,
        isFavorite: Bool = false,
        useCount: Int = 1
    ) {
        self.id = id
        self.content = content
        self.type = type
        self.contentHash = contentHash ?? Self.hash(type: type, content: content)
        self.imageFile = imageFile
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.imageByteCount = imageByteCount
        self.fileURLs = fileURLs
        self.sourceAppName = sourceAppName
        self.sourceAppBundleID = sourceAppBundleID
        self.timestamp = timestamp
        self.isPinned = isPinned
        self.isFavorite = isFavorite
        self.useCount = useCount
    }

    // MARK: Hashing

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256(_ string: String) -> String {
        sha256(Data(string.utf8))
    }

    static func hash(type: ClipboardType, content: String) -> String {
        sha256("\(type.rawValue)|\(content)")
    }

    // MARK: Computed

    var charCount: Int { content.count }

    var wordCount: Int {
        content.split { $0.isWhitespace || $0.isNewline }.count
    }

    var lineCount: Int {
        guard !content.isEmpty else { return 0 }
        return content.components(separatedBy: .newlines).count
    }

    var fileCount: Int { fileURLs?.count ?? 0 }

    var fileNames: [String] {
        (fileURLs ?? []).map { URL(fileURLWithPath: $0).lastPathComponent }
    }

    /// Compact multi-line preview used in list rows / popup rows.
    var preview: String {
        switch type {
        case .image:
            return ""
        case .file:
            let names = fileNames
            if names.isEmpty { return content }
            if names.count == 1 { return names[0] }
            return names[0] + " +\(names.count - 1)"
        default:
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count > 240 {
                return String(trimmed.prefix(240)) + "…"
            }
            return trimmed
        }
    }

    var imageSizeDescription: String? {
        guard let bytes = imageByteCount else { return nil }
        if bytes >= 1_048_576 {
            return String(format: "%.1f MB", Double(bytes) / 1_048_576)
        }
        return String(format: "%d KB", max(1, bytes / 1024))
    }

    var dimensionsDescription: String? {
        guard let w = imageWidth, let h = imageHeight else { return nil }
        return "\(w) × \(h)"
    }

    /// Whether the item matches a free text query.
    func matches(query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return true }
        if content.localizedCaseInsensitiveContains(q) { return true }
        if type == .file, let urls = fileURLs,
           urls.contains(where: { $0.localizedCaseInsensitiveContains(q) }) { return true }
        if let name = sourceAppName, name.localizedCaseInsensitiveContains(q) { return true }
        return false
    }
}

// MARK: - Legacy migration model (old SwiftUI version stored items in UserDefaults)

struct LegacyClipboardItem: Codable {
    let id: UUID
    var content: String
    var imageData: Data?
    var type: String
    var sourceApp: String?
    var sourceAppName: String?
    var timestamp: Date
    var isPinned: Bool
    var isFavorite: Bool
    var useCount: Int
}
