import AppKit
import SwiftUI
import VaultPanelCore
import VaultPanelUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model = VaultModel(
        registry: ProviderRegistry([OnePasswordProvider(), ProtonPassProvider()]),
        preferredProviderID: UserDefaults.standard.string(forKey: "selectedProvider")
    )
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var observers: [NSObjectProtocol] = []
    private var keepOpen = false
    private var restorePending = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        item.button?.image = NSImage(systemSymbolName: "lock.rectangle.stack", accessibilityDescription: "VaultPanel")
        item.button?.image?.isTemplate = true
        item.button?.toolTip = "VaultPanel — password quick access"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        popover.contentViewController = NSHostingController(rootView: VaultPanelView(model: model))
        popover.contentSize = NSSize(width: 375, height: 560)
        popover.behavior = .transient
        popover.delegate = self
        model.onBusyChanged = { [weak self] busy in self?.busyChanged(busy) }
        model.onProviderChanged = { id in UserDefaults.standard.set(id, forKey: "selectedProvider") }
        let center = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                      NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.closeAndLock() }
            })
        }
        if CommandLine.arguments.contains("--show") {
            DispatchQueue.main.async { [weak self] in self?.toggle() }
        }
    }

    @objc private func toggle() {
        if popover.isShown {
            guard model.operation == nil else { return }
            keepOpen = false; restorePending = false
            popover.performClose(nil)
        } else {
            model.open()
            showPanel()
        }
    }

    private func showPanel() {
        guard let button = statusItem?.button else { return }
        if !popover.isShown { popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY) }
        NSApplication.shared.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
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
    }
    func applicationWillTerminate(_ notification: Notification) { closeAndLock() }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
