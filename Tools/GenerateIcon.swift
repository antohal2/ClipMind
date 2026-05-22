#!/usr/bin/swift
// Tools/GenerateIcon.swift
// Usage: swift Tools/GenerateIcon.swift
// Run from the project root. Generates AppIcon PNGs and Contents.json into
// Resources/Assets.xcassets/AppIcon.appiconset/

import AppKit
import CoreGraphics
import Foundation

// Initialise AppKit so SF Symbol APIs are available.
let _ = NSApplication.shared

// MARK: - Paths

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardized
let projectRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let outputDir = projectRoot
    .appendingPathComponent("Resources/Assets.xcassets/AppIcon.appiconset")

try! FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

// MARK: - Icon sizes

struct IconSpec {
    let idiom  = "mac"
    let size: Int    // logical size (e.g. 16 for "16x16")
    let scale: Int   // @1x or @2x
    var pixels: Int  { size * scale }
    var sizeTag: String { "\(size)x\(size)" }
    var scaleTag: String { "\(scale)x" }
    var filename: String { "icon_\(size)x\(size)@\(scale)x.png" }
}

let specs: [IconSpec] = [
    IconSpec(size: 16,  scale: 1),
    IconSpec(size: 16,  scale: 2),
    IconSpec(size: 32,  scale: 1),
    IconSpec(size: 32,  scale: 2),
    IconSpec(size: 128, scale: 1),
    IconSpec(size: 128, scale: 2),
    IconSpec(size: 256, scale: 1),
    IconSpec(size: 256, scale: 2),
    IconSpec(size: 512, scale: 1),
    IconSpec(size: 512, scale: 2),
]

// MARK: - Drawing

func makeIconData(pixels: Int) -> Data? {
    let size = CGFloat(pixels)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

    guard let ctx = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else { return nil }

    // Flip coordinate system so top-left is origin (matches AppKit convention)
    ctx.translateBy(x: 0, y: size)
    ctx.scaleBy(x: 1, y: -1)

    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    let cornerRadius = size * 0.2247  // macOS Big Sur squircle approximation

    // Clip to rounded rect background
    let bgPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.addPath(bgPath)
    ctx.clip()

    // Blue → purple gradient, top-left to bottom-right
    let colors: CFArray = [
        CGColor(red: 0.0,   green: 0.478, blue: 1.0, alpha: 1.0),  // #007AFF
        CGColor(red: 0.576, green: 0.0,   blue: 1.0, alpha: 1.0),  // #9400FF
    ] as CFArray

    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: 0),
            end: CGPoint(x: size, y: size),
            options: []
        )
    }

    // Draw SF Symbol centred, white
    let symbolConfig = NSImage.SymbolConfiguration(pointSize: size * 0.5, weight: .regular)
        .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))

    if let sym = NSImage(systemSymbolName: "brain.head.profile", accessibilityDescription: nil),
       let configured = sym.withSymbolConfiguration(symbolConfig) {
        let pad = size * 0.18
        let symRect = CGRect(x: pad, y: pad, width: size - pad * 2, height: size - pad * 2)
        if let cg = configured.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            ctx.draw(cg, in: symRect)
        }
    }

    guard let cgImage = ctx.makeImage() else { return nil }

    let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: pixels, height: pixels))
    guard let tiff = nsImage.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:])
    else { return nil }

    return png
}

// MARK: - Generate PNGs

var generated = 0
for spec in specs {
    if let data = makeIconData(pixels: spec.pixels) {
        let url = outputDir.appendingPathComponent(spec.filename)
        try! data.write(to: url)
        print("✓ \(spec.filename)  (\(spec.pixels)×\(spec.pixels))")
        generated += 1
    } else {
        print("✗ Failed to generate \(spec.filename)")
    }
}

// MARK: - Contents.json

let images = specs.map { spec in
    """
        {
          "filename" : "\(spec.filename)",
          "idiom" : "\(spec.idiom)",
          "scale" : "\(spec.scaleTag)",
          "size" : "\(spec.sizeTag)"
        }
    """
}.joined(separator: ",\n")

let contentsJSON = """
{
  "images" : [
\(images)
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""

let contentsURL = outputDir.appendingPathComponent("Contents.json")
try! contentsJSON.write(to: contentsURL, atomically: true, encoding: .utf8)
print("✓ Contents.json")

print("\nDone — generated \(generated)/\(specs.count) icons.")
