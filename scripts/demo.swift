// Compose the native SwiftUI fixture captures into a looping, silent walkthrough.
import AppKit
import ImageIO
import UniformTypeIdentifiers

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let frames: [(String, String, Double)] = [
    ("locked", "Unlock with Touch ID or your Mac password", 1.55),
    ("search", "Click a row to show its actions", 1.45),
    ("expanded", "Click the handle to copy the displayed text", 1.5),
    ("handle", "Ready to paste", 0.9),
    ("g", "Search across projects", 0.24),
    ("gi", "Search across projects", 0.18),
    ("git", "Search across projects", 0.22),
    ("github", "⌘U   Copy saved username", 1.3),
    ("username", "↩   Copy password", 1.4),
    ("copied", "⌘V   Paste in your app", 1.75)
]
let gif = CGImageDestinationCreateWithURL(directory.appendingPathComponent("demo.gif") as CFURL,
                                          UTType.gif.identifier as CFString, frames.count, nil)!
CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
for (name, caption, delay) in frames {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 960, pixelsHigh: 1024, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = NSSize(width: 480, height: 512)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor(white: 0.095, alpha: 1).setFill()
    NSBezierPath(rect: NSRect(origin: .zero, size: bitmap.size)).fill()
    let image = NSImage(contentsOf: directory.appendingPathComponent(name + ".png"))!
    let width: CGFloat = name == "locked" ? 320 : 432
    let size = NSSize(width: width, height: width * image.size.height / image.size.width)
    let rect = NSRect(x: 240 - width / 2, y: name == "locked" ? 211 : 490 - size.height,
                      width: size.width, height: size.height)
    let panel = NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
    shadow.shadowOffset = NSSize(width: 0, height: -5)
    shadow.shadowBlurRadius = 14
    shadow.set()
    NSColor(white: 0.14, alpha: 1).setFill()
    panel.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    panel.addClip()
    image.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()
    NSColor.white.withAlphaComponent(0.17).setStroke()
    panel.lineWidth = 0.65
    panel.stroke()
    let text = NSAttributedString(string: caption, attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor(white: 0.92, alpha: 1)
    ])
    text.draw(at: NSPoint(x: (480 - text.size().width) / 2, y: 17))
    NSGraphicsContext.restoreGraphicsState()
    CGImageDestinationAddImage(gif, bitmap.cgImage!, [kCGImagePropertyGIFDictionary:
        [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
}
guard CGImageDestinationFinalize(gif) else { fatalError("Could not write the walkthrough") }
