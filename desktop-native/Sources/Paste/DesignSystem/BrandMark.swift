import SwiftUI

// MARK: - Brand palette & geometry

/// Single source of truth for the Paste logo. The same normalized geometry and
/// palette drive the in-app `BrandMark`, the generated AppIcon and the menu-bar
/// template glyph (`scripts/icon-generator/main.swift`).
enum BrandPalette {
    static let azure = Color(red: 0.30, green: 0.67, blue: 1.00)
    static let blue = Color(red: 0.30, green: 0.40, blue: 1.00)
    static let violet = Color(red: 0.56, green: 0.30, blue: 0.99)
    static let coral = Color(red: 1.00, green: 0.48, blue: 0.35)
    static let coralDeep = Color(red: 1.00, green: 0.36, blue: 0.42)
    static let lineIndigo = Color(red: 0.34, green: 0.38, blue: 0.98)
    static let lineSoft = Color(red: 0.70, green: 0.74, blue: 1.00)
    static let cardBottom = Color(red: 0.94, green: 0.955, blue: 1.00)
    static let glow = Color(red: 0.36, green: 0.42, blue: 1.00)
}

/// All coordinates are normalized to a 1×1 tile with a top-left origin.
enum BrandGeometry {
    static let tileRadius: CGFloat = 0.2245

    static let backSheet = CGRect(x: 0.375, y: 0.315, width: 0.41, height: 0.555)
    static let backRadius: CGFloat = 0.085

    static let card = CGRect(x: 0.235, y: 0.225, width: 0.465, height: 0.585)
    static let cardRadius: CGFloat = 0.095

    static let clip = CGRect(x: 0.350, y: 0.140, width: 0.235, height: 0.120)
    static let clipRadius: CGFloat = 0.060
    static let clipHoleCenter = CGPoint(x: 0.4675, y: 0.192)
    static let clipHoleRadius: CGFloat = 0.028

    static let lineHeight: CGFloat = 0.056
    static let lines: [CGRect] = [
        CGRect(x: 0.315, y: 0.405, width: 0.305, height: lineHeight),
        CGRect(x: 0.315, y: 0.515, width: 0.235, height: lineHeight),
        CGRect(x: 0.315, y: 0.625, width: 0.150, height: lineHeight)
    ]

    /// Bounding box of the glyph (card + clip + back sheet) in normalized tile space.
    static let glyphCenter = CGPoint(x: 0.510, y: 0.505)
    static let glyphHeightSpan: CGFloat = 0.730
}

// MARK: - Renderer

enum BrandRenderer {

    private static func scaled(_ rect: CGRect, _ s: CGFloat) -> CGRect {
        CGRect(x: rect.minX * s, y: rect.minY * s, width: rect.width * s, height: rect.height * s)
    }

    private static func rounded(_ rect: CGRect, radius: CGFloat, _ s: CGFloat) -> Path {
        Path(roundedRect: scaled(rect, s), cornerRadius: radius * s, style: .continuous)
    }

    private static func holePath(_ s: CGFloat) -> Path {
        let c = BrandGeometry.clipHoleCenter
        let r = BrandGeometry.clipHoleRadius * s
        return Path(ellipseIn: CGRect(x: c.x * s - r, y: c.y * s - r, width: r * 2, height: r * 2))
    }

    private static func cardWithLinesPath(_ s: CGFloat) -> Path {
        var path = rounded(BrandGeometry.card, radius: BrandGeometry.cardRadius, s)
        for line in BrandGeometry.lines {
            path.addPath(rounded(line, radius: line.height / 2, s))
        }
        return path
    }

    private static func clipRingPath(_ s: CGFloat) -> Path {
        var path = rounded(BrandGeometry.clip, radius: BrandGeometry.clipRadius, s)
        path.addPath(holePath(s))
        return path
    }

    /// Full-color tile + glass clipboard glyph, used for the app icon and `BrandMark`.
    static func drawTile(in context: inout GraphicsContext, size: CGSize) {
        let s = min(size.width, size.height)
        let full = Path(CGRect(origin: .zero, size: size))

        // Tile background with glass highlights
        context.drawLayer { ctx in
            let tile = Path(roundedRect: CGRect(origin: .zero, size: size),
                            cornerRadius: BrandGeometry.tileRadius * s, style: .continuous)
            let bg = GraphicsContext.Shading.linearGradient(
                Gradient(stops: [
                    .init(color: BrandPalette.azure, location: 0.0),
                    .init(color: BrandPalette.blue, location: 0.48),
                    .init(color: BrandPalette.violet, location: 1.0)
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: size.width, y: size.height)
            )
            ctx.fill(tile, with: bg)
            ctx.clip(to: tile)

            let glow = GraphicsContext.Shading.radialGradient(
                Gradient(colors: [Color.white.opacity(0.34), Color.white.opacity(0.0)]),
                center: CGPoint(x: size.width * 0.16, y: size.height * 0.06),
                startRadius: 0,
                endRadius: size.width * 0.86
            )
            ctx.fill(full, with: glow)

            let shade = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Color.clear, Color.black.opacity(0.16)]),
                startPoint: CGPoint(x: size.width * 0.5, y: size.height * 0.48),
                endPoint: CGPoint(x: size.width * 0.5, y: size.height)
            )
            ctx.fill(full, with: shade)

            let rim = GraphicsContext.Shading.linearGradient(
                Gradient(stops: [
                    .init(color: Color.white.opacity(0.55), location: 0.0),
                    .init(color: Color.white.opacity(0.08), location: 0.55),
                    .init(color: Color.white.opacity(0.03), location: 1.0)
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: size.width, y: size.height)
            )
            ctx.stroke(tile, with: rim, lineWidth: max(0.75, s * 0.012))
        }

        // Back sheet (history stack)
        context.drawLayer { ctx in
            ctx.addFilter(.shadow(color: .black.opacity(0.14), radius: 0.020 * s, x: 0, y: 0.012 * s))
            let p = rounded(BrandGeometry.backSheet, radius: BrandGeometry.backRadius, s)
            ctx.fill(p, with: .color(.white.opacity(0.40)))
            ctx.stroke(p, with: .color(.white.opacity(0.28)), lineWidth: max(0.5, s * 0.006))
        }

        // Front card with line cut-outs
        context.drawLayer { ctx in
            ctx.addFilter(.shadow(color: .black.opacity(0.22), radius: 0.034 * s, x: 0, y: 0.022 * s))
            let card = cardWithLinesPath(s)
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Color.white, BrandPalette.cardBottom]),
                startPoint: CGPoint(x: 0.5 * s, y: BrandGeometry.card.minY * s),
                endPoint: CGPoint(x: 0.5 * s, y: BrandGeometry.card.maxY * s)
            )
            ctx.fill(card, with: shading, style: FillStyle(eoFill: true))
        }

        // Content lines
        let lineShadings: [GraphicsContext.Shading] = [
            .linearGradient(
                Gradient(colors: [BrandPalette.lineIndigo, BrandPalette.violet]),
                startPoint: CGPoint(x: BrandGeometry.lines[0].minX * s, y: BrandGeometry.lines[0].midY * s),
                endPoint: CGPoint(x: BrandGeometry.lines[0].maxX * s, y: BrandGeometry.lines[0].midY * s)
            ),
            .color(BrandPalette.lineSoft),
            .linearGradient(
                Gradient(colors: [BrandPalette.coral, BrandPalette.coralDeep]),
                startPoint: CGPoint(x: BrandGeometry.lines[2].minX * s, y: BrandGeometry.lines[2].midY * s),
                endPoint: CGPoint(x: BrandGeometry.lines[2].maxX * s, y: BrandGeometry.lines[2].midY * s)
            )
        ]
        for (index, line) in BrandGeometry.lines.enumerated() {
            context.fill(rounded(line, radius: line.height / 2, s), with: lineShadings[index])
        }

        // Coral clip with punched hole (even-odd ring)
        context.drawLayer { ctx in
            ctx.addFilter(.shadow(color: .black.opacity(0.18), radius: 0.016 * s, x: 0, y: 0.010 * s))
            let ring = clipRingPath(s)
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [BrandPalette.coral, BrandPalette.coralDeep]),
                startPoint: CGPoint(x: 0.5 * s, y: BrandGeometry.clip.minY * s),
                endPoint: CGPoint(x: 0.5 * s, y: BrandGeometry.clip.maxY * s)
            )
            ctx.fill(ring, with: shading, style: FillStyle(eoFill: true))
        }
    }

    /// Monochrome template glyph (black with alpha) for the menu bar.
    static func drawGlyph(in context: inout GraphicsContext, size: CGSize) {
        let s = min(size.width, size.height)

        // Back sheet, slightly transparent for depth. Subtract the card so the
        // card's line cut-outs stay fully transparent instead of revealing it.
        let back = rounded(BrandGeometry.backSheet, radius: BrandGeometry.backRadius, s)
        let cardArea = rounded(BrandGeometry.card, radius: BrandGeometry.cardRadius, s)
        context.fill(back.subtracting(cardArea), with: .color(.black.opacity(0.55)))

        // Front card with line cut-outs
        let card = cardWithLinesPath(s)
        context.fill(card, with: .color(.black), style: FillStyle(eoFill: true))

        // Clip ring with punched hole
        let ring = clipRingPath(s)
        context.fill(ring, with: .color(.black), style: FillStyle(eoFill: true))
    }
}

// MARK: - SwiftUI views

/// The full-color Paste logo tile. Scales cleanly from 16 pt to 1024 px.
struct BrandTile: View {
    var body: some View {
        Canvas { context, size in
            BrandRenderer.drawTile(in: &context, size: size)
        }
    }
}

/// Monochrome template glyph matching the logo, scaled to fill its canvas.
struct BrandGlyph: View {
    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let scale = 0.93 / BrandGeometry.glyphHeightSpan
            context.translateBy(
                x: size.width / 2 - BrandGeometry.glyphCenter.x * scale * s,
                y: size.height / 2 - BrandGeometry.glyphCenter.y * scale * s
            )
            context.scaleBy(x: scale, y: scale)
            BrandRenderer.drawGlyph(in: &context, size: CGSize(width: s, height: s))
        }
    }
}

/// In-app brand mark (sidebar header, settings About section, etc.).
struct BrandMark: View {
    var size: CGFloat = 26

    var body: some View {
        BrandTile()
            .frame(width: size, height: size)
            .shadow(color: BrandPalette.glow.opacity(0.35), radius: size * 0.20, y: size * 0.08)
    }
}
