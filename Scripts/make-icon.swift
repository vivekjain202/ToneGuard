import AppKit
import Foundation

let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("Resources/AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]

func drawIcon(size: Int) -> Data? {
    let side = CGFloat(size)
    let image = NSImage(size: NSSize(width: side, height: side))
    image.lockFocus()
    let canvas = NSRect(x: 0, y: 0, width: side, height: side)
    let radius = side * 0.22
    let background = NSBezierPath(roundedRect: canvas.insetBy(dx: 1, dy: 1), xRadius: radius, yRadius: radius)
    NSGradient(colors: [NSColor(red: 0.16, green: 0.12, blue: 0.44, alpha: 1), NSColor(red: 0.37, green: 0.19, blue: 0.69, alpha: 1)])?
        .draw(in: background, angle: -45)

    let shield = NSBezierPath()
    shield.move(to: NSPoint(x: side * 0.50, y: side * 0.80))
    shield.curve(to: NSPoint(x: side * 0.76, y: side * 0.68), controlPoint1: NSPoint(x: side * 0.59, y: side * 0.80), controlPoint2: NSPoint(x: side * 0.70, y: side * 0.75))
    shield.line(to: NSPoint(x: side * 0.71, y: side * 0.40))
    shield.curve(to: NSPoint(x: side * 0.50, y: side * 0.17), controlPoint1: NSPoint(x: side * 0.68, y: side * 0.29), controlPoint2: NSPoint(x: side * 0.57, y: side * 0.20))
    shield.curve(to: NSPoint(x: side * 0.29, y: side * 0.40), controlPoint1: NSPoint(x: side * 0.43, y: side * 0.20), controlPoint2: NSPoint(x: side * 0.32, y: side * 0.29))
    shield.line(to: NSPoint(x: side * 0.24, y: side * 0.68))
    shield.curve(to: NSPoint(x: side * 0.50, y: side * 0.80), controlPoint1: NSPoint(x: side * 0.30, y: side * 0.75), controlPoint2: NSPoint(x: side * 0.41, y: side * 0.80))
    shield.close()
    NSColor.white.withAlphaComponent(0.96).setFill()
    shield.fill()

    let bubble = NSBezierPath(roundedRect: NSRect(x: side * 0.35, y: side * 0.43, width: side * 0.30, height: side * 0.18), xRadius: side * 0.05, yRadius: side * 0.05)
    NSColor(red: 0.28, green: 0.15, blue: 0.61, alpha: 1).setFill()
    bubble.fill()
    let tail = NSBezierPath()
    tail.move(to: NSPoint(x: side * 0.44, y: side * 0.44))
    tail.line(to: NSPoint(x: side * 0.42, y: side * 0.36))
    tail.line(to: NSPoint(x: side * 0.51, y: side * 0.44))
    tail.close()
    tail.fill()
    NSColor(red: 0.98, green: 0.37, blue: 0.37, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: side * 0.40, y: side * 0.50, width: side * 0.20, height: max(1, side * 0.025)), xRadius: 2, yRadius: 2).fill()

    image.unlockFocus()
    return image.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }
}

for (name, size) in sizes {
    guard let data = drawIcon(size: size) else { fatalError("Could not render \(name)") }
    try data.write(to: iconset.appendingPathComponent(name))
}

print("Rendered \(iconset.path)")
