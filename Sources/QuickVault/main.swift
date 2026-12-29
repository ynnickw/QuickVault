import AppKit
import Combine
import SwiftUI
import QuickVaultCore
import QuickVaultUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model = VaultModel(
        registry: .builtIn,
        preferredProviderID: UserDefaults.standard.string(forKey: "selectedProvider")
    )
    private let popover = NSPopover()
    private let preferences = VaultPreferences(defaults: .standard)
    private let shortcuts = VaultShortcuts(defaults: .standard)
    private var settings: SettingsWindowController?
    private var pasteObservation: AnyCancellable?
    private var statusItem: NSStatusItem?
    private var observers: [NSObjectProtocol] = []
    private var keepOpen = false
    private var restorePending = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        installApplicationMenu()
        preferences.onChange = { [weak self] options in self?.apply(options) }
        apply(preferences.options)
        shortcuts.onAction = { [weak self] action in
            switch action {
            case .toggle: self?.toggle()
            case .lock: self?.closeAndLock()
            }
        }
        shortcuts.start()
        shortcuts.onBindingsChanged = { [weak self] in self?.updateTooltip() }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        item.button?.image = model.menuBarIcon
        item.button?.setAccessibilityLabel("QuickVault")
        updateTooltip()
        item.button?.target = self
        item.button?.action = #selector(statusClick)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        popover.contentViewController = NSHostingController(rootView: QuickVaultView(model: model,
            icons: ProjectIcons(directory: ProjectIcons.localDirectory),
            onDismiss: { [weak self] in self?.dismissPanel() },
            onResize: { [weak self] size in self?.popover.resizeVaultPanel(to: size) }
        ) { [weak self] in
            self?.openSettings()
        })
        popover.contentSize = model.panelSize
        popover.animates = false
        popover.behavior = .transient
        popover.delegate = self
        model.onBusyChanged = { [weak self] busy in self?.busyChanged(busy) }
        model.onCopied = { [weak self] in self?.finishCopy() }
        pasteObservation = model.$waitingForPassword.removeDuplicates().dropFirst().sink { [weak self] waiting in
            guard let self, self.model.operation == nil else { return }
            self.popover.behavior = waiting ? .applicationDefined : .transient
            // If the clipboard timer expires during a paste, retire the inactive panel.
            if !waiting && !NSApp.isActive {
                // Let the published change settle before panelClosed() can run.
                DispatchQueue.main.async { [weak self] in
                    guard let self, !NSApp.isActive, !self.model.waitingForPassword,
                          self.model.operation == nil, self.popover.isShown else { return }
                    self.popover.close()
                }
            }
        }
        model.onProviderChanged = { id in UserDefaults.standard.set(id, forKey: "selectedProvider") }
        let center = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                      NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.closeAndLock() }
            })
        }
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.closeAndLock() }
        })
        if CommandLine.arguments.contains("--settings") {
            DispatchQueue.main.async { [weak self] in self?.openSettings() }
        } else if CommandLine.arguments.contains("--show") {
            DispatchQueue.main.async { [weak self] in self?.toggle() }
        } else if UserDefaults.standard.string(forKey: "selectedProvider") == nil {
            DispatchQueue.main.async { [weak self] in self?.openSettings() }
        }
    }

    private func apply(_ options: VaultOptions) {
        model.configure(options)
        NSApp.appearance = options.appearance.appearance
        popover.appearance = options.appearance.appearance
        let policy: NSApplication.ActivationPolicy = options.showInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        let restore = settings?.window?.isKeyWindow == true
        if !NSApp.setActivationPolicy(policy) {
            preferences.options.showInDock = NSApp.activationPolicy() == .regular
        } else if restore {
            DispatchQueue.main.async { [weak self] in
                NSApp.activate()
                self?.settings?.window?.makeKeyAndOrderFront(nil)
            }
        }
    }

    private func updateTooltip() {
        statusItem?.button?.toolTip = ["QuickVault", shortcuts.toggleLabel].compactMap { $0 }.joined(separator: "  ")
    }

    private func appCommands(_ menu: NSMenu) {
        menu.addItem(withTitle: "About QuickVault", action: #selector(showAbout), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Show QuickVault", action: #selector(openPanel), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Lock QuickVault", action: #selector(closeAndLock), keyEquivalent: "l").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit QuickVault", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func showAbout() {
        if NSApp.isHidden { NSApp.unhide(nil) }
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    private func installApplicationMenu() {
        let main = NSMenu()
        let app = NSMenu(title: "QuickVault")
        appCommands(app)
        let edit = NSMenu(title: "Edit")
        for (name, selector, key) in [("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
                                      ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: name, action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(closeWindow), keyEquivalent: "w").target = self
        for menu in [app, edit, window] {
            main.addItem(withTitle: menu.title, action: nil, keyEquivalent: "").submenu = menu
        }
        NSApp.mainMenu = main
    }

    @objc private func closeWindow() {
        if popover.isShown { dismissPanel() }
        else { NSApp.keyWindow?.performClose(nil) }
    }

    @objc private func statusClick() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            appCommands(menu)
            menu.popUp(positioning: nil, at: .zero, in: statusItem?.button)
        } else { toggle() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if settings?.window?.isVisible == true { openSettings() }
        else if !popover.isShown { openPanel() }
        return true
    }

    @objc private func openPanel() {
        guard !popover.isShown, model.operation == nil else { return }
        settings?.window?.orderOut(nil)
        model.open()
        popover.contentSize = model.panelSize
        showPanel()
    }

    private func dismissPanel() {
        guard model.operation == nil else { return }
        keepOpen = false
        restorePending = false
        popover.close()
        if NSApp.isActive { NSApp.hide(nil) }
    }

    @objc private func toggle() {
        if popover.isShown { dismissPanel() } else { openPanel() }
    }

    @objc private func openSettings() {
        guard model.operation == nil else { return }
        keepOpen = false; restorePending = false
        popover.close()
        model.checkInstallation()
        let needsSetup = !model.installed || (model.unlocked && model.accounts.isEmpty)
        if settings == nil {
            settings = SettingsWindowController(model: model, preferences: preferences, shortcuts: shortcuts) { [weak self] in
                self?.openPanel()
            }
        }
        if needsSetup || UserDefaults.standard.string(forKey: "selectedProvider") == nil {
            settings?.select(.providers)
        }
        if NSApp.isHidden { NSApp.unhide(nil) }
        NSApp.activate()
        settings?.showWindow(nil)
        settings?.window?.makeKeyAndOrderFront(nil)
    }

    private func showPanel() {
        guard let button = statusItem?.button else { return }
        if NSApp.isHidden { NSApp.unhide(nil) }
        if !popover.isShown { popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY) }
        NSApp.activate()
        popover.contentViewController?.view.window?.makeKey()
    }

    private func finishCopy() {
        // An asynchronous fetch may have queued showPanel(). Don't steal focus
        // back from the app the user has already switched to for pasting.
        restorePending = false
        if !model.waitingForPassword && preferences.options.closeAfterCopy { dismissPanel() }
    }

    private func busyChanged(_ busy: Bool) {
        if !busy && model.connectionReady && UserDefaults.standard.string(forKey: "selectedProvider") == nil {
            UserDefaults.standard.set(model.providerID, forKey: "selectedProvider")
        }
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
            self.popover.behavior = self.model.waitingForPassword ? .applicationDefined : .transient
        }
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        model.operation == nil && !restorePending && !model.waitingForPassword
    }
    func popoverDidClose(_ notification: Notification) {
        if model.operation == nil && !restorePending { model.panelClosed() }
    }

    @objc private func closeAndLock() {
        keepOpen = false; restorePending = false
        model.lock()
        popover.close()
        settings?.window?.orderOut(nil)
    }
    func applicationWillTerminate(_ notification: Notification) {
        shortcuts.stop()
        closeAndLock()
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
