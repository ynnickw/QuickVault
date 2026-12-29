import AppKit
import QuickVaultCore
import SwiftUI
import XCTest
@testable import QuickVaultUI

@MainActor final class MenuBarTests: XCTestCase {
    func testMenuBarMarkHasTransparentBackgroundAndKeyhole() throws {
        _ = NSApplication.shared
        let mark = VaultMark.menuBarIcon
        XCTAssertTrue(mark.isTemplate)
        let data = try XCTUnwrap(mark.tiffRepresentation)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: data))
        func alpha(_ x: Int, _ y: Int) throws -> CGFloat {
            try XCTUnwrap(bitmap.colorAt(x: x * bitmap.pixelsWide / 18, y: y * bitmap.pixelsHigh / 16)).alphaComponent
        }
        XCTAssertLessThan(try alpha(17, 1), 0.05)
        XCTAssertLessThan(try alpha(0, 15), 0.05)
        XCTAssertLessThan(try alpha(10, 8), 0.05)
        XCTAssertGreaterThan(try alpha(5, 8), 0.95)
    }

    // NSHostingView.cacheDisplay omits the active popover's composited glass.
    // Opt in on a desktop. Capture only this test's own window with synthetic logins.
    func testMenuBarPopoverContrast() async throws {
        guard let directory = ProcessInfo.processInfo.environment["QUICKVAULT_POPOVER_TEST"] else {
            throw XCTSkip("Optional menu bar rendering check requires a desktop")
        }
        let out = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let app = NSApplication.shared
        let original = app.appearance
        let policy = app.activationPolicy()
        app.setActivationPolicy(.accessory)
        if !app.isRunning { app.finishLaunching() }
        let bar = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let board = NSPasteboard.withUniqueName()
        let popover = NSPopover()
        defer {
            popover.close()
            NSStatusBar.system.removeStatusItem(bar)
            board.releaseGlobally()
            app.appearance = original
            app.setActivationPolicy(policy)
        }
        let button = try XCTUnwrap(bar.button)
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources")
        let auth = TestAuthentication()
        auth.delay = .milliseconds(650)
        let model = VaultModel(registry: ProviderRegistry([DemoProvider(isProton: true, accountDelay: .milliseconds(800))]),
                               authenticator: auth, clipboard: ExpiringClipboard(board: board),
                               resources: resources)
        defer { model.lock() }
        button.image = model.menuBarIcon
        XCTAssertLessThanOrEqual(try XCTUnwrap(button.image).size.height, NSStatusBar.system.thickness)
        var options = VaultOptions()
        options.instantCopies = true
        model.configure(options)
        popover.animates = false
        popover.behavior = .applicationDefined
        popover.contentViewController = NSHostingController(rootView: QuickVaultView(model: model,
            onResize: { [weak popover] in popover?.resizeVaultPanel(to: $0) }))
        func show() {
            model.open()
            popover.contentSize = model.panelSize
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            app.activate()
            popover.contentViewController?.view.window?.makeKey()
        }
        func capture(_ name: String, row: Int? = nil) async throws {
            try await Task.sleep(for: .milliseconds(300))
            let window = try XCTUnwrap(popover.contentViewController?.view.window)
            guard popover.isShown, window.isVisible, window.isKeyWindow, window.windowNumber > 0 else {
                return XCTFail("Expected an active fixture popover")
            }
            let file = out.appendingPathComponent(name + ".png")
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-x", "-o", "-l\(window.windowNumber)", file.path]
            try process.run()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: file)))
            let scale = CGFloat(bitmap.pixelsWide) / window.frame.width
            let inset = (window.frame.height - model.panelSize.height) / 2
            let y = inset + (row.map { 128 + CGFloat($0) * 56 } ?? 99)
            for offset: CGFloat in row == nil ? [0] : [-101, 101] {
                let x = window.frame.width / 2 + offset
                let contrast = try labelContrast(bitmap, x: x * scale, y: y * scale, scale: scale)
                print(name, Int(offset), "contrast", contrast)
                XCTAssertGreaterThan(contrast, 4.5, "Low contrast in \(name) at \(x)")
            }
        }
        try await Task.sleep(for: .milliseconds(350))
        for mode in ["system", "dark", "light"] {
            app.appearance = mode == "system" ? nil : NSAppearance(named: mode == "dark" ? .darkAqua : .aqua)
            popover.appearance = app.appearance
            show()
            try await capture(mode + "-lock")
            model.unlock()
            try await capture(mode + "-confirm")
            XCTAssertEqual(model.operation, .authenticating)
            for _ in 0..<100 {
                if model.operation != .authenticating { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            try await capture(mode + "-loading")
            for _ in 0..<100 {
                if model.operation == nil { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            guard model.filtered.count > 1 else { return XCTFail("Missing fixture logins") }
            try await capture(mode + "-email", row: 0)
            model.quickCopy(.email, item: model.filtered[0])
            XCTAssertTrue(model.waitingForPassword)
            try await capture(mode + "-email-copied", row: 0)
            model.selected = model.filtered[1]
            popover.close()
            model.panelClosed()
            XCTAssertFalse(model.waitingForPassword)
            show()
            try await capture(mode + "-reopen", row: 1)
            model.quickCopy(.password, item: model.filtered[1])
            try await capture(mode + "-copied", row: 1)
            popover.close()
            model.lock()
        }
    }

    // Sample inside the capsule, excluding its edge and shortcut. Percentiles
    // ignore individual outliers while retaining the text and its background.
    private func labelContrast(_ image: NSBitmapImageRep, x: CGFloat, y: CGFloat, scale: CGFloat) throws -> CGFloat {
        func linear(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        var levels: [CGFloat] = []
        for j in Int(y - 8 * scale)..<Int(y + 8 * scale) {
            for i in Int(x - 44 * scale)..<Int(x + 44 * scale) {
                let c = try XCTUnwrap(image.colorAt(x: i, y: j)?.usingColorSpace(.sRGB))
                levels.append(0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent)
                              + 0.0722 * linear(c.blueComponent))
            }
        }
        levels.sort()
        return (levels[levels.count * 98 / 100] + 0.05) / (levels[levels.count * 2 / 100] + 0.05)
    }
}
