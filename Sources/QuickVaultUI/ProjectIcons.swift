import AppKit
import SwiftUI

/// Local artwork only. Project names are compared with filenames, never used
/// as arbitrary paths, and no vault data is sent to an icon lookup service.
@MainActor public final class ProjectIcons: ObservableObject {
    public static var localDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("QuickVault/Project Icons", isDirectory: true)
    }

    private let directory: URL?
    @Published private var images: [String: NSImage] = [:]

    public init(directory: URL? = nil) {
        self.directory = directory
        guard let directory,
              let files = try? FileManager.default.contentsOfDirectory(at: directory,
                  includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
                  options: [.skipsHiddenFiles]) else { return }
        for file in files where file.pathExtension.lowercased() == "png" {
            guard let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
                  values.isRegularFile == true, values.isSymbolicLink == false,
                  let size = values.fileSize, size <= 2_000_000,
                  let data = try? Data(contentsOf: file), let image = Self.icon(data) else { continue }
            images[file.deletingPathExtension().lastPathComponent.lowercased()] = image
        }
    }

    func image(for project: String) -> NSImage? { images[Self.filename(project)] }

    private static func icon(_ data: Data) -> NSImage? {
        guard let bitmap = NSBitmapImageRep(data: data),
              bitmap.pixelsWide == 96, bitmap.pixelsHigh == 96 else { return nil }
        let image = NSImage(size: NSSize(width: 16, height: 16))
        image.addRepresentation(bitmap)
        // Render a transparent white glyph as a native template in both appearances.
        var visible = 0, white = 0
        for y in stride(from: 0, to: 96, by: 2) {
            for x in stride(from: 0, to: 96, by: 2) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { return image }
                if color.alphaComponent < 0.25 { continue }
                visible += 1
                if min(color.redComponent, color.greenComponent, color.blueComponent) > 0.95 { white += 1 }
            }
        }
        image.isTemplate = visible < 48 * 48 && white * 100 > visible * 98
        return image
    }

    private static func filename(_ project: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        return project.lowercased().addingPercentEncoding(withAllowedCharacters: allowed)?.lowercased() ?? ""
    }

    /// Save a small, rasterized copy without keeping a reference to the original file.
    func set(_ source: URL, for project: String) throws {
        let name = Self.filename(project)
        guard let directory, !name.isEmpty, let original = NSImage(contentsOf: source),
              original.isValid, original.size.width > 0, original.size.height > 0,
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 96, pixelsHigh: 96,
                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { throw CocoaError(.fileReadCorruptFile) }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        let scale = 96 / max(original.size.width, original.size.height)
        let w = original.size.width * scale, h = original.size.height * scale
        original.draw(in: NSRect(x: (96 - w) / 2, y: (96 - h) / 2, width: w, height: h))
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]), let image = Self.icon(png) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try png.write(to: directory.appendingPathComponent(name + ".png"), options: .atomic)
        images[name] = image
    }

    func choose(for project: String) {
        let panel = NSOpenPanel()
        panel.title = "Choose an icon for \(project)"
        panel.allowedContentTypes = [.png, .jpeg, .heic, .svg, .icns]
        panel.prompt = "Use Icon"
        panel.begin { [weak self] response in
            guard response == .OK, let file = panel.url else { return }
            do { try self?.set(file, for: project) }
            catch {
                let alert = NSAlert()
                alert.messageText = "Couldn’t save this project icon."
                alert.informativeText = "Choose a different image and try again."
                alert.runModal()
            }
        }
    }
}

struct ProjectAvatar: View {
    let name: String
    let image: NSImage?
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).renderingMode(image.isTemplate ? .template : .original)
                    .resizable().scaledToFit().foregroundStyle(.primary)
            } else if name.lowercased() == "personal" {
                Image(systemName: "person.fill").font(.system(size: size * 0.48)).foregroundStyle(.secondary)
            } else {
                Text(String(name.prefix(1)).uppercased()).font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .background(image == nil ? Color.primary.opacity(0.07) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
        .accessibilityHidden(true)
    }
}
