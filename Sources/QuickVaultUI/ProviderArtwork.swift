import AppKit
import SwiftUI
import QuickVaultCore

extension VaultModel {
    public var menuBarIcon: NSImage? {
        guard let image = (artwork.appIcon ?? NSApp.applicationIconImage)?.copy() as? NSImage else { return nil }
        let side = min(22, NSStatusBar.system.thickness)
        image.size = NSSize(width: side, height: side)
        image.isTemplate = false
        return image
    }
}

/// Local app icon and Settings artwork. Never request logos over the network.
@MainActor final class ProviderArtwork {
    private let directory: URL?
    private var logos: [String: NSImage] = [:]
    let appIcon: NSImage?

    init(resources: URL?) {
        directory = resources?.appendingPathComponent("Providers", isDirectory: true)
        appIcon = resources.flatMap { NSImage(contentsOf: $0.appendingPathComponent("QuickVault.png")) }
    }

    func image(for provider: ProviderDescriptor) -> NSImage? {
        let name = provider.logoResource
        if let image = logos[name] { return image }
        guard !name.isEmpty, !name.contains("/"), let directory,
              let image = NSImage(contentsOf: directory.appendingPathComponent(name + ".png")),
              image.isValid else { return nil }
        // Give native menus a sensible intrinsic size while retaining the source pixels.
        let scale = 16 / max(image.size.width, image.size.height, 1)
        image.size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        logos[name] = image
        return image
    }

    func logo(for provider: ProviderDescriptor, size: CGFloat) -> some View {
        let icon = image(for: provider).map { Image(nsImage: $0).renderingMode(.original) }
            ?? Image(systemName: "key.horizontal")
        return icon.resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
