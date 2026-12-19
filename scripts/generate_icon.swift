// Draws the Rim app icon: a dark trackpad with light gathering on its right edge.
// Usage: swiftc scripts/generate_icon.swift -o /tmp/generate_icon && /tmp/generate_icon <output folder>
//        iconutil -c icns <output folder>/AppIcon.iconset -o Resources/AppIcon.icns
import AppKit
import SwiftUI

func gray(_ white: Double, _ opacity: Double = 1) -> Color { Color(.sRGB, white: white, opacity: opacity) }

/// Drawn on a 1024 pt canvas with the standard macOS icon margins.
struct RimIcon: View {
    /// Small sizes get a lighter body and a bolder, larger edge so they stay legible on dark backgrounds.
    let isSmall: Bool

    private let plate = RoundedRectangle(cornerRadius: 186, style: .continuous)
    private var pad: RoundedRectangle { RoundedRectangle(cornerRadius: isSmall ? 130 : 120, style: .continuous) }
    private var padSize: CGFloat { isSmall ? 600 : 560 }

    var body: some View {
        ZStack {
            plate.fill(LinearGradient(
                colors: isSmall ? [gray(0.34), gray(0.17)] : [gray(0.25), gray(0.09)],
                startPoint: .top, endPoint: .bottom
            ))

            pad.stroke(gray(1, isSmall ? 0.22 : 0.11), lineWidth: isSmall ? 44 : 14)
                .frame(width: padSize, height: padSize)

            ZStack {
                pad.stroke(gray(1), lineWidth: 64).blur(radius: 46).opacity(0.55)
                pad.stroke(gray(1), lineWidth: isSmall ? 84 : 40)
            }
            .frame(width: padSize, height: padSize)
            .frame(width: 824, height: 824)
            .mask(RadialGradient(
                stops: [
                    .init(color: .white, location: 0),
                    .init(color: .white.opacity(0.85), location: 0.35),
                    .init(color: .clear, location: 1)
                ],
                center: UnitPoint(x: 0.84, y: 0.40), startRadius: 0, endRadius: 470
            ))
        }
        .frame(width: 824, height: 824)
        .clipShape(plate)
        .overlay(plate.strokeBorder(
            LinearGradient(colors: [gray(1, 0.42), gray(1, 0.06)], startPoint: .top, endPoint: .bottom),
            lineWidth: isSmall ? 12 : 5
        ))
        .shadow(color: gray(0, 0.35), radius: 22, y: 14)
        .frame(width: 1024, height: 1024)
    }
}

@MainActor func generate(in folder: URL) throws {
    let iconset = folder.appendingPathComponent("AppIcon.iconset")
    try? FileManager.default.removeItem(at: iconset)
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let pixels = points * scale
            let renderer = ImageRenderer(content: RimIcon(isSmall: points <= 32))
            renderer.scale = CGFloat(pixels) / 1024
            guard let image = renderer.cgImage,
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            precondition(image.width == pixels && image.height == pixels)
            let suffix = scale == 2 ? "@2x" : ""
            try png.write(to: iconset.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
        }
    }
}

guard CommandLine.arguments.count == 2 else {
    print("Usage: generate_icon <output folder>")
    exit(1)
}
try MainActor.assumeIsolated {
    _ = NSApplication.shared
    try generate(in: URL(fileURLWithPath: CommandLine.arguments[1]))
}
