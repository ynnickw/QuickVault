import AppKit
import SwiftUI
import QuickVaultCore
import QuickVaultUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model = VaultModel(
        registry: ProviderRegistry([OnePasswordProvider(), ProtonPassProvider()]),
        preferredProviderID: UserDefaults.standard.string(forKey: "selectedProvider")
    )
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var observers: [NSObjectProtocol] = []
    private var keepOpen = false
    private var restorePending = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        item.button?.image = NSImage(systemSymbolName: "lock.rectangle.stack", accessibilityDescription: "QuickVault")
        item.button?.image?.isTemplate = true
        item.button?.toolTip = "QuickVault — password quick access"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        popover.contentViewController = NSHostingController(rootView: QuickVaultView(model: model,
            icons: ProjectIcons(directory: ProjectIcons.localDirectory), onResize: { [weak self] size in
            self?.popover.contentSize = size
        }) { [weak self] in
            self?.openSettings()
        })
        popover.contentSize = model.panelSize
        popover.animates = false
        popover.behavior = .transient
        popover.delegate = self
        model.onBusyChanged = { [weak self] busy in self?.busyChanged(busy) }
        model.onCopied = { [weak self] in self?.finishCopy() }
        model.onProviderChanged = { id in UserDefaults.standard.set(id, forKey: "selectedProvider") }
        let center = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                      NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.closeAndLock() }
            })
        }
        if CommandLine.arguments.contains("--settings") {
            DispatchQueue.main.async { [weak self] in self?.openSettings() }
        } else if CommandLine.arguments.contains("--show") {
            DispatchQueue.main.async { [weak self] in self?.toggle() }
        }
    }

    @objc private func toggle() {
        if popover.isShown {
            guard model.operation == nil else { return }
            keepOpen = false; restorePending = false
            popover.performClose(nil)
        } else {
            settingsWindow?.orderOut(nil)
            model.open()
            popover.contentSize = model.panelSize
            showPanel()
        }
    }

    private func openSettings() {
        guard model.operation == nil else { return }
        keepOpen = false; restorePending = false
        popover.performClose(nil)
        model.checkInstallation()
        if settingsWindow == nil {
            let controller = NSHostingController(rootView: QuickVaultSettingsView(model: model))
            let window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable]
            window.title = "QuickVault Settings"
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 380, height: 230))
            window.center()
            settingsWindow = window
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showPanel() {
        guard let button = statusItem?.button else { return }
        if !popover.isShown { popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY) }
        NSApplication.shared.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func finishCopy() {
        // Cancel deferred restoration before returning keyboard focus for ⌘V.
        keepOpen = false
        restorePending = false
        popover.close()
        if NSApp.isActive { NSApp.hide(nil) }
    }

    private func busyChanged(_ busy: Bool) {
        if busy {
            // Both the system auth sheet and the provider's own authorization prompt
            // can steal focus. Pin the panel until the specific request finishes.
            keepOpen = popover.isShown
            popover.behavior = .applicationDefined
            return
        }
        restorePending = keepOpen; keepOpen = false
        DispatchQueue.main.async { [weak self] in
            guard let self, self.model.operation == nil else { return }
            if self.restorePending { self.showPanel() }
            self.restorePending = false
            self.popover.behavior = .transient
        }
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        model.operation == nil && !restorePending
    }
    func popoverDidClose(_ notification: Notification) {
        if model.operation == nil && !restorePending { model.panelClosed() }
    }

    private func closeAndLock() {
        keepOpen = false; restorePending = false
        model.lock()
        popover.close()
        settingsWindow?.orderOut(nil)
    }
    func applicationWillTerminate(_ notification: Notification) { closeAndLock() }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
