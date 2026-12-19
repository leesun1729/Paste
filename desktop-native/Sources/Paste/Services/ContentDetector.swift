import AppKit
import SwiftUI

/// Heuristic content type detection for clipboard text.
enum ContentDetector {

    // MARK: - Type detection

    static func detectType(_ text: String) -> ClipboardType {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .text }

        if isColor(trimmed) { return .color }
        if isJSON(trimmed) { return .json }
        if isURL(trimmed) { return .url }
        if isEmail(trimmed) { return .email }
        if isPhone(trimmed) { return .phone }
        if isHTML(trimmed) { return .html }
        if isMarkdown(trimmed) { return .markdown }
        if isCode(trimmed) { return .code }
        return .text
    }

    // MARK: - Individual detectors

    static func isURL(_ s: String) -> Bool {
        guard !s.contains(where: { $0.isWhitespace }) else { return false }
        let lower = s.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("ftp://") {
            return s.count > 8
        }
        if lower.hasPrefix("www."), s.contains(".") {
            return s.count > 5
        }
        return false
    }

    static func isEmail(_ s: String) -> Bool {
        guard !s.contains(where: { $0.isWhitespace }) else { return false }
        guard s.contains("@") else { return false }
        let pattern = #"^[A-Z0-9a-z._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$"#
        return s.range(of: pattern, options: .regularExpression) != nil
    }

    static func isPhone(_ s: String) -> Bool {
        guard s.count >= 7, s.count <= 24 else { return false }
        let allowed = CharacterSet(charactersIn: "+0123456789 ()-.")
        guard s.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        let digits = s.filter(\.isNumber)
        return digits.count >= 7
    }

    static func isJSON(_ s: String) -> Bool {
        guard let first = s.first, first == "{" || first == "[" else { return false }
        guard let last = s.last, last == "}" || last == "]" else { return false }
        guard let data = s.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data, options: [])) != nil
    }

    static func isColor(_ s: String) -> Bool {
        parseColor(s) != nil
    }

    static func isHTML(_ s: String) -> Bool {
        let lower = s.lowercased()
        if lower.hasPrefix("<!doctype html") || lower.hasPrefix("<html") { return true }
        let tags = s.components(separatedBy: "<").count - 1
        let closers = s.components(separatedBy: ">").count - 1
        return tags >= 2 && closers >= 2 && (lower.contains("</") || lower.contains("/>"))
            && s.range(of: #"<\s*(div|span|p|a|img|br|h[1-6]|ul|ol|li|table|tr|td|script|style|body|head|meta|link|button|input|section|article|header|footer|strong|em)\b"#, options: .regularExpression) != nil
    }

    static func isMarkdown(_ s: String) -> Bool {
        if s.contains("```") { return true }
        let patterns = [
            #"(?m)^#{1,6}\s+\S"#,             // headings
            #"(?m)^\s*[-*+]\s+\S"#,           // bullet list
            #"(?m)^\s*\d+\.\s+\S"#,           // ordered list
            #"(?m)^\s*>\s+\S"#,               // blockquote
            #"\[[^\]]+\]\([^)]+\)"#,          // link
            #"\*\*[^*\n]+\*\*"#,              // bold
            #"(?m)^\s*\|.+\|"#                // table
        ]
        return patterns.contains { s.range(of: $0, options: .regularExpression) != nil }
    }

    static func isCode(_ s: String) -> Bool {
        let lines = s.components(separatedBy: .newlines)
        let keywords = [
            "func ", "class ", "struct ", "enum ", "import ", "def ", "function ",
            "return ", "const ", "let ", "var ", "public ", "private ", "static ",
            "interface ", "#include", "#import", "package ", "namespace ", "<?php",
            "SELECT ", "INSERT ", "UPDATE ", "CREATE TABLE", "=>", "->", "::",
            "console.log", "printf(", "System.out", "fn ", "impl ", "using "
        ]
        let hasKeyword = keywords.contains { s.contains($0) }
        let punctuation = s.filter { "{}[]();=<>".contains($0) }.count
        if hasKeyword && (lines.count >= 2 || punctuation >= 2) { return true }
        if punctuation >= 6 && lines.count >= 2 { return true }
        // Indented multi-line blocks are usually code
        if lines.count >= 3 {
            let indented = lines.filter { $0.hasPrefix("    ") || $0.hasPrefix("\t") }.count
            if indented >= 2 && punctuation >= 2 { return true }
        }
        return false
    }

    // MARK: - Color parsing (hex / rgb() / rgba() / hsl() / css names)

    private static let namedColors: [String: UInt32] = [
        "black": 0x000000, "white": 0xFFFFFF, "red": 0xFF0000, "green": 0x008000,
        "blue": 0x0000FF, "yellow": 0xFFFF00, "orange": 0xFFA500, "purple": 0x800080,
        "pink": 0xFFC0CB, "gray": 0x808080, "grey": 0x808080, "cyan": 0x00FFFF,
        "magenta": 0xFF00FF, "brown": 0xA52A2A, "teal": 0x008080, "indigo": 0x4B0082,
        "lime": 0x00FF00, "navy": 0x000080, "maroon": 0x800000, "olive": 0x808000,
        "silver": 0xC0C0C0, "gold": 0xFFD700, "coral": 0xFF7F50, "crimson": 0xDC143C,
        "violet": 0xEE82EE, "tomato": 0xFF6347, "salmon": 0xFA8072, "khaki": 0xF0E68C
    ]

    static func parseColor(_ raw: String) -> NSColor? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty, s.count <= 48 else { return nil }

        // Named colors
        if let hex = namedColors[s] {
            return colorFromHex(hex)
        }

        // #RGB / #RGBA / #RRGGBB / #RRGGBBAA
        if s.hasPrefix("#") {
            let hex = String(s.dropFirst())
            guard hex.allSatisfy({ $0.isHexDigit }) else { return nil }
            switch hex.count {
            case 3:
                let expanded = hex.map { "\($0)\($0)" }.joined()
                return colorFromHexString(expanded + "ff")
            case 4:
                let expanded = hex.map { "\($0)\($0)" }.joined()
                return colorFromHexString(expanded)
            case 6:
                return colorFromHexString(hex + "ff")
            case 8:
                return colorFromHexString(hex)
            default:
                return nil
            }
        }

        // rgb() / rgba()
        if s.hasPrefix("rgb(") || s.hasPrefix("rgba(") {
            let inner = s.drop { $0 != "(" }.dropFirst().dropLast()
            let parts = inner.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 3 || parts.count == 4 else { return nil }
            guard let r = Double(parts[0]), let g = Double(parts[1]), let b = Double(parts[2]) else { return nil }
            var a = 1.0
            if parts.count == 4 { guard let alpha = Double(parts[3]) else { return nil }; a = min(max(alpha, 0), 1) }
            return NSColor(srgbRed: CGFloat(min(max(r, 0), 255)) / 255,
                           green: CGFloat(min(max(g, 0), 255)) / 255,
                           blue: CGFloat(min(max(b, 0), 255)) / 255,
                           alpha: CGFloat(a))
        }

        // hsl() / hsla()
        if s.hasPrefix("hsl(") || s.hasPrefix("hsla(") {
            let inner = s.drop { $0 != "(" }.dropFirst().dropLast()
            let parts = inner.replacingOccurrences(of: "%", with: "")
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 3 || parts.count == 4,
                  let h = Double(parts[0]), let sat = Double(parts[1]), let light = Double(parts[2]) else { return nil }
            var a = 1.0
            if parts.count == 4 { guard let alpha = Double(parts[3]) else { return nil }; a = min(max(alpha, 0), 1) }
            return hslToNSColor(h: h, s: sat / 100, l: light / 100, a: a)
        }

        return nil
    }

    private static func colorFromHex(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1)
    }

    private static func colorFromHexString(_ hex: String) -> NSColor? {
        guard hex.count == 8, let value = UInt32(hex, radix: 16) else { return nil }
        return NSColor(srgbRed: CGFloat((value >> 24) & 0xFF) / 255,
                       green: CGFloat((value >> 16) & 0xFF) / 255,
                       blue: CGFloat((value >> 8) & 0xFF) / 255,
                       alpha: CGFloat(value & 0xFF) / 255)
    }

    private static func hslToNSColor(h: Double, s: Double, l: Double, a: Double) -> NSColor {
        let c = (1 - abs(2 * l - 1)) * s
        let hp = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
        let x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1))
        var r = 0.0, g = 0.0, b = 0.0
        switch hp {
        case 0..<1: (r, g, b) = (c, x, 0)
        case 1..<2: (r, g, b) = (x, c, 0)
        case 2..<3: (r, g, b) = (0, c, x)
        case 3..<4: (r, g, b) = (0, x, c)
        case 4..<5: (r, g, b) = (x, 0, c)
        default:    (r, g, b) = (c, 0, x)
        }
        let m = l - c / 2
        return NSColor(srgbRed: CGFloat(r + m), green: CGFloat(g + m), blue: CGFloat(b + m), alpha: CGFloat(a))
    }

    /// Hex representation (e.g. `#3B82F6`) for any color.
    static func hexString(for color: NSColor) -> String {
        guard let c = color.usingColorSpace(.sRGB) else { return "#000000" }
        return String(format: "#%02X%02X%02X",
                      Int(round(c.redComponent * 255)),
                      Int(round(c.greenComponent * 255)),
                      Int(round(c.blueComponent * 255)))
    }

    // MARK: - JSON formatting

    static func prettyJSON(_ s: String) -> String {
        guard let data = s.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data, options: []),
              let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
              let str = String(data: pretty, encoding: .utf8) else {
            return s
        }
        return str
    }

    // MARK: - Query highlighting

    /// Returns an attributed string with all occurrences of `query` highlighted.
    static func highlighted(_ text: String, query: String, accent: NSColor) -> AttributedString {
        var attributed = AttributedString(text)
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return attributed }

        var searchRange = text.startIndex..<text.endIndex
        while let range = text.range(of: q, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange) {
            if let attrRange = Range(range, in: attributed) {
                attributed[attrRange].foregroundColor = Color(nsColor: accent)
                attributed[attrRange].font = .system(size: 13, weight: .semibold)
            }
            if range.upperBound >= text.endIndex { break }
            searchRange = range.upperBound..<text.endIndex
        }
        return attributed
    }
}
