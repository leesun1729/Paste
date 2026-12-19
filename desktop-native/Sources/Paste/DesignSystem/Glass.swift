import SwiftUI
import AppKit

// MARK: - Vibrancy backdrop (AppKit)

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}

// MARK: - Glass window backdrop

/// Full-window glass background: behind-window vibrancy + Liquid Glass (macOS 26+) or a frosted tint fallback.
struct GlassBackdrop: View {
    var cornerRadius: CGFloat = 22
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if #available(macOS 26.0, *) {
                // True Liquid Glass: samples/refracts whatever sits behind the window.
                // (Layering NSVisualEffectView underneath makes it milky and opaque.)
                Rectangle()
                    .fill(Color.clear)
                    .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            } else {
                VisualEffectView(material: .underWindowBackground, blendingMode: .behindWindow)
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color.white.opacity(0.08), Color.white.opacity(0.02)]
                        : [Color.white.opacity(0.38), Color.white.opacity(0.10)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }

            // Subtle adaptive tint for text legibility while keeping the glass translucent
            Color(nsColor: .windowBackgroundColor)
                .opacity(colorScheme == .dark ? 0.52 : 0.62)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .allowsHitTesting(false)
    }
}

// MARK: - Glass border

struct GlassBorder: ViewModifier {
    var cornerRadius: CGFloat = 22
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color.white.opacity(0.30), Color.white.opacity(0.06)]
                            : [Color.white.opacity(0.90), Color.black.opacity(0.07)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
        )
    }
}

extension View {
    func glassBorder(cornerRadius: CGFloat = 22) -> some View {
        modifier(GlassBorder(cornerRadius: cornerRadius))
    }
}

// MARK: - Glass card

struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 16
    var padding: CGFloat = 16
    let content: Content
    @Environment(\.colorScheme) private var colorScheme

    init(cornerRadius: CGFloat = 16, padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background { background }
    }

    @ViewBuilder
    private var background: some View {
        if #available(macOS 26.0, *) {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.clear)
                .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )
        }
    }
}

// MARK: - Subtle translucent surface (rows, fields)

struct TranslucentSurface: View {
    var cornerRadius: CGFloat = 12
    var fillOpacity: Double = 0.055
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color.primary.opacity(colorScheme == .dark ? fillOpacity : fillOpacity * 0.75))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.07), lineWidth: 0.75)
            )
    }
}

// MARK: - Glass button styles

struct GlassPillButtonStyle: ButtonStyle {
    var prominent: Bool = false
    var tint: Color = .accentColor
    var cornerRadius: CGFloat = 10
    var hPad: CGFloat = 12
    var vPad: CGFloat = 6

    func makeBody(configuration: Configuration) -> some View {
        GlassPillButtonContent(configuration: configuration, style: self)
    }
}

private struct GlassPillButtonContent: View {
    let configuration: ButtonStyleConfiguration
    let style: GlassPillButtonStyle
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        content
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }

    @ViewBuilder
    private var content: some View {
        let label = configuration.label
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, style.hPad)
            .padding(.vertical, style.vPad)
            .contentShape(Rectangle())

        if #available(macOS 26.0, *) {
            if style.prominent {
                label
                    .foregroundStyle(.white)
                    .glassEffect(.regular.tint(style.tint).interactive(), in: .rect(cornerRadius: style.cornerRadius))
            } else {
                label
                    .foregroundStyle(.primary)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: style.cornerRadius))
            }
        } else {
            label
                .foregroundStyle(style.prominent ? Color.white : Color.primary)
                .background(
                    RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
                        .fill(style.prominent
                              ? style.tint
                              : Color.primary.opacity(hovering ? 0.12 : 0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )
        }
    }
}

// MARK: - Small icon button (inline hover actions, toolbar)

struct HoverIconButton: View {
    let icon: String
    var tint: Color = .secondary
    var size: CGFloat = 24
    var iconSize: CGFloat = 11
    var help: String = ""
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(hovering ? tint : tint.opacity(0.9))
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .fill(Color.primary.opacity(hovering ? 0.14 : 0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(help)
    }
}

// MARK: - Toolbar chip button (view mode toggle, etc.)

struct ToolbarIconButton: View {
    let icon: String
    var active: Bool = false
    var help: String = ""
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(active ? Color.accentColor : Color.secondary)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(active
                              ? Color.accentColor.opacity(0.16)
                              : Color.primary.opacity(hovering ? 0.09 : 0.0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(help)
    }
}

// MARK: - Type icon badge & type pill

struct TypeIconBadge: View {
    let type: ClipboardType
    var size: CGFloat = 38

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(type.tint.opacity(0.15))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(type.tint.opacity(0.22), lineWidth: 0.75)
            )
            .overlay(
                Image(systemName: type.iconName)
                    .font(.system(size: size * 0.40, weight: .semibold))
                    .foregroundStyle(type.tint)
            )
            .frame(width: size, height: size)
    }
}

struct TypeBadge: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9, weight: .bold))
            .tracking(0.4)
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(tint.opacity(0.14), in: Capsule())
    }
}

// MARK: - Keycap

struct Keycap: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
            )
    }
}

// MARK: - Source app icon

final class AppIconCache {
    static let shared = AppIconCache()
    private let cache = NSCache<NSString, NSImage>()

    func icon(for bundleID: String?) -> NSImage? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        if let cached = cache.object(forKey: bundleID as NSString) { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 32, height: 32)
        cache.setObject(icon, forKey: bundleID as NSString)
        return icon
    }
}

struct SourceAppIcon: View {
    let bundleID: String?
    var size: CGFloat = 13

    var body: some View {
        if let icon = AppIconCache.shared.icon(for: bundleID) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            Image(systemName: "app.dashed")
                .font(.system(size: size - 2))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Relative time

struct RelativeTimeText: View {
    let date: Date
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Text(relativeString)
            .font(.system(size: 10.5, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private var relativeString: String {
        let interval = max(0, -date.timeIntervalSinceNow)
        if interval < 60 { return settings.t("time.justNow") }
        if interval < 3600 { return settings.f("time.minutesAgo", Int(interval / 60)) }
        if interval < 86400 { return settings.f("time.hoursAgo", Int(interval / 3600)) }
        if interval < 604800 { return settings.f("time.daysAgo", Int(interval / 86400)) }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.primary.opacity(0.05))
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75))
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 64, height: 64)
            .padding(.bottom, 4)

            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)

            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 280)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(GlassPillButtonStyle(hPad: 14, vPad: 6))
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
