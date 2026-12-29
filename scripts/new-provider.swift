#!/usr/bin/env swift
import AppKit

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let args = CommandLine.arguments
guard args.count == 2, args[1].range(of: #"\A[A-Z][a-zA-Z0-9]{1,39}\z"#, options: .regularExpression) != nil else {
    stop("Usage: ./scripts/new-provider.swift ExampleVault (start with an uppercase letter, then letters or digits)")
}
let name = args[1]
let id = name.lowercased()
let root = URL(fileURLWithPath: #filePath).standardizedFileURL.deletingLastPathComponent().deletingLastPathComponent()
let registry = root.appendingPathComponent("Sources/QuickVaultCore/Provider.swift")
let marker = "        // Register additional providers here."
let source = try String(contentsOf: registry, encoding: .utf8)
guard source.components(separatedBy: marker).count == 2 else { stop("Check the registration marker in Provider.swift.") }
guard !source.lowercased().contains("\(id)provider()") else { stop("\(name) is already registered.") }

func template(_ file: String) throws -> Data {
    let text = try String(contentsOf: root.appendingPathComponent("scripts/templates/\(file).swift.template"), encoding: .utf8)
    return Data(text.replacingOccurrences(of: "__NAME__", with: name).replacingOccurrences(of: "__ID__", with: id).utf8)
}

// Locally drawn placeholder. Replace with artwork the provider permits you to redistribute.
func placeholder() throws -> Data {
    let rect = NSRect(x: 0, y: 0, width: 128, height: 128)
    let image = NSImage(size: rect.size)
    image.lockFocus()
    NSColor(white: 0.27, alpha: 1).setFill()
    NSBezierPath(roundedRect: rect, xRadius: 30, yRadius: 30).fill()
    let glyph = NSAttributedString(string: String(name.prefix(1)), attributes: [
        .font: NSFont.systemFont(ofSize: 76, weight: .semibold), .foregroundColor: NSColor.white
    ])
    glyph.draw(at: NSPoint(x: (128 - glyph.size().width) / 2, y: (128 - glyph.size().height) / 2))
    image.unlockFocus()
    guard let tiff = image.tiffRepresentation,
          let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    else { stop("Could not draw the placeholder icon.") }
    return png
}

let files: [(String, Data)] = [
    ("Sources/QuickVaultCore/\(name)Provider.swift", try template("Provider")),
    ("Tests/QuickVaultTests/\(name)ProviderTests.swift", try template("ProviderTests")),
    ("Resources/Providers/\(id).png", try placeholder())
]
var created = [URL]()
do {
    for (path, data) in files {
        let url = root.appendingPathComponent(path)
        try data.write(to: url, options: .withoutOverwriting)
        created.append(url)
    }
    try source.replacingOccurrences(of: marker, with: "        \(name)Provider(),\n" + marker)
        .write(to: registry, atomically: true, encoding: .utf8)
} catch {
    for url in created { try? FileManager.default.removeItem(at: url) }
    stop("Could not add \(name). Check for existing files. \(error.localizedDescription)")
}
print("""
Registered \(name) in Settings → Providers. No live commands are enabled.
\(files.map { $0.0 }.joined(separator: "\n"))
Run swift test --filter \(name)ProviderTests
Follow docs/providers.md to replace the example commands, artwork and fixtures.
""")
