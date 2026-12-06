import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let sizes = [("16x16",16), ("16x16@2x",32), ("32x32",32), ("32x32@2x",64),
             ("128x128",128), ("128x128@2x",256), ("256x256",256), ("256x256@2x",512),
             ("512x512",512), ("512x512@2x",1024)]
for (name, size) in sizes {
    let n = CGFloat(size)
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let inset = n * 0.06
    let rect = NSRect(x: inset, y: inset, width: n - inset*2, height: n - inset*2)
    let base = NSBezierPath(roundedRect: rect, xRadius: n*0.22, yRadius: n*0.22)
    NSColor(red: 0.07, green: 0.17, blue: 0.19, alpha: 1).setFill()
    base.fill()
    let panelRect = NSRect(x: n*0.19, y: n*0.22, width: n*0.62, height: n*0.56)
    let panel = NSBezierPath(roundedRect: panelRect, xRadius: n*0.11, yRadius: n*0.11)
    NSColor(red: 0.16, green: 0.55, blue: 0.56, alpha: 1).setFill()
    panel.fill()
    NSColor.white.withAlphaComponent(0.9).setStroke()
    let outline = NSBezierPath(roundedRect: NSRect(x:n*0.30,y:n*0.33,width:n*0.40,height:n*0.34),xRadius:n*0.065,yRadius:n*0.065)
    outline.lineWidth = n*0.045; outline.stroke()
    let dot = NSBezierPath(ovalIn: NSRect(x: n*0.45,y: n*0.43,width:n*0.10,height:n*0.10))
    NSColor.white.setFill(); dot.fill()
    let stem = NSBezierPath(roundedRect:NSRect(x:n*0.485,y:n*0.385,width:n*0.03,height:n*0.082),xRadius:n*0.015,yRadius:n*0.015)
    stem.fill()
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("icon_\(name).png"))
}
