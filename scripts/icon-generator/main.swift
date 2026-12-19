// Generates the Paste logo assets from the shared SwiftUI brand geometry in
// desktop-native/Sources/Paste/DesignSystem/BrandMark.swift.
//
// Build & run from the repository root:
//   SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
//   swiftc -O -sdk "$SDK" -target arm64-apple-macos14.0 \
//     -o /tmp/paste-icon-gen scripts/icon-generator/main.swift \
//     desktop-native/Sources/Paste/DesignSystem/BrandMark.swift
//   /tmp/paste-icon-gen desktop-native/Sources/Paste/Resources /tmp/Paste.iconset
//   iconutil -c icns /tmp/Paste.iconset -o desktop-native/Sources/Paste/Resources/AppIcon.icns

import SwiftUI
import AppKit

/// macOS app icon: 824×824 logo tile centered on a 1024 canvas with the standard icon shadow.
struct AppIconView: View {
    var size: CGFloat = 1024

    var body: some View {
        let tile = size * (824.0 / 1024.0)
        BrandTile()
            .frame(width: tile, height: tile)
            .shadow(color: .black.opacity(0.28), radius: size * 0.017, x: 0, y: size * 0.012)
            .frame(width: size, height: size)
    }
}

@MainActor
func renderPNG<V: View>(_ view: V, pixelSize: Int) -> Data {
    let side = CGFloat(pixelSize)
    let renderer = ImageRenderer(content: view.frame(width: side, height: side))
    renderer.scale = 1
    renderer.isOpaque = false
    guard let cg = renderer.cgImage else {
        fatalError("ImageRenderer failed for \(pixelSize)px")
    }
    let rep = NSBitmapImageRep(cgImage: cg)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG encode failed for \(pixelSize)px")
    }
    return data
}

@MainActor
func run() throws {
    let args = CommandLine.arguments
    guard args.count >= 3 else {
        print("usage: icon-generator <resources-dir> <iconset-dir>")
        exit(1)
    }
    let resourcesDir = URL(fileURLWithPath: args[1], isDirectory: true)
    let iconsetDir = URL(fileURLWithPath: args[2], isDirectory: true)
    let fm = FileManager.default
    try fm.createDirectory(at: resourcesDir, withIntermediateDirectories: true)
    try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

    // 1024 master PNG
    let master = renderPNG(AppIconView(size: 1024), pixelSize: 1024)
    try master.write(to: resourcesDir.appendingPathComponent("AppIcon.png"))

    // iconset entries for iconutil
    let entries: [(String, Int)] = [
        ("icon_16x16", 16), ("icon_16x16@2x", 32),
        ("icon_32x32", 32), ("icon_32x32@2x", 64),
        ("icon_128x128", 128), ("icon_128x128@2x", 256),
        ("icon_256x256", 256), ("icon_256x256@2x", 512),
        ("icon_512x512", 512), ("icon_512x512@2x", 1024)
    ]
    for (name, px) in entries {
        let data = renderPNG(AppIconView(size: CGFloat(px)), pixelSize: px)
        try data.write(to: iconsetDir.appendingPathComponent("\(name).png"))
    }

    // Menu bar template glyph (18 pt @2x = 36 px, black + alpha)
    let glyph = renderPNG(BrandGlyph(), pixelSize: 36)
    try glyph.write(to: resourcesDir.appendingPathComponent("StatusBarIcon.png"))

    print("Wrote AppIcon.png, StatusBarIcon.png and \(entries.count) iconset files")
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
try MainActor.assumeIsolated { try run() }
