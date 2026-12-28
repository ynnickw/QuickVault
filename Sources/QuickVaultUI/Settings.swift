import SwiftUI
import AppKit
import ServiceManagement
import QuickVaultCore

public enum SettingsPane: String, CaseIterable {
    case general = "General", shortcuts = "Shortcuts", security = "Security"
    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .shortcuts: return "keyboard"
        case .security: return "lock.shield"
        }
    }
    var identifier: NSToolbarItem.Identifier { .init(rawValue) }
}

/// A real preferences toolbar keeps the selected pane and keyboard navigation
/// in sync with the Mac window, including when the Dock icon is hidden.
@MainActor public final class SettingsWindowController: NSWindowController, NSToolbarDelegate, NSWindowDelegate {
    private let model: VaultModel
    private let preferences: VaultPreferences
    private let shortcuts: VaultShortcuts
    private let toolbar = NSToolbar(identifier: "QuickVault.Settings")

    public init(model: VaultModel, preferences: VaultPreferences, shortcuts: VaultShortcuts) {
        self.model = model
        self.preferences = preferences
        self.shortcuts = shortcuts
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: QuickVaultSettingsView.size),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        super.init(window: window)
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.toolbarStyle = .preference
        toolbar.allowsUserCustomization = false
        toolbar.displayMode = .iconAndLabel
        toolbar.delegate = self
        window.toolbar = toolbar
        select(.general)
        window.center()
        window.setFrameAutosaveName("QuickVault.Settings")
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    public func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsPane.allCases.map(\.identifier)
    }
    public func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }
    public func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }
    public func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                        willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let pane = SettingsPane(rawValue: id.rawValue) else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = pane.rawValue
        item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.rawValue)
        item.target = self
        item.action = #selector(selectPane(_:))
        return item
    }
    @objc private func selectPane(_ sender: NSToolbarItem) {
        if let pane = SettingsPane(rawValue: sender.itemIdentifier.rawValue) { select(pane) }
    }
    public func select(_ pane: SettingsPane) {
        shortcuts.cancelRecording()
        toolbar.selectedItemIdentifier = pane.identifier
        window?.title = pane.rawValue
        window?.contentView = NSHostingView(rootView: QuickVaultSettingsView(model: model,
            preferences: preferences, shortcuts: shortcuts, pane: pane))
        window?.setContentSize(QuickVaultSettingsView.size)
    }
    public func windowDidResignKey(_ notification: Notification) { shortcuts.cancelRecording() }
    public func windowWillClose(_ notification: Notification) { shortcuts.cancelRecording() }
}

public struct QuickVaultSettingsView: View {
    public static let size = NSSize(width: 514, height: 448)
    @ObservedObject var model: VaultModel
    @ObservedObject var preferences: VaultPreferences
    @ObservedObject var shortcuts: VaultShortcuts
    let pane: SettingsPane
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemMessage: String?
    @State private var installedIDs: Set<String>
    @State private var checks = 0

    @MainActor public init(model: VaultModel, preferences: VaultPreferences? = nil,
                           shortcuts: VaultShortcuts? = nil, pane: SettingsPane = .general) {
        self.model = model
        self.preferences = preferences ?? VaultPreferences()
        self.shortcuts = shortcuts ?? VaultShortcuts()
        self.pane = pane
        _installedIDs = State(initialValue: pane == .general ? model.registry.installedIDs : [])
    }

    public var body: some View {
        Group {
            if pane == .general {
                ScrollView { content }.scrollBounceBehavior(.basedOnSize)
            } else {
                content
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(.primary)
        .onAppear { updateState() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { event in
            guard (event.object as? NSWindow)?.delegate is SettingsWindowController else { return }
            updateState()
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch pane {
            case .general: general
            case .shortcuts: keyboard
            case .security: security
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 19)
    }

    private var general: some View {
        Group {
            VStack(alignment: .leading, spacing: 8) {
                heading("Appearance")
                HStack(spacing: 12) {
                    ForEach(VaultAppearance.allCases, id: \.self) { style in
                        let selected = style == preferences.options.appearance
                        Button { preferences.options.appearance = style } label: {
                            VStack(spacing: 6) {
                                AppearanceSample(style: style, selected: selected)
                                Text(style.rawValue.capitalized)
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? .primary : .secondary)
                            }.contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            VStack(alignment: .leading, spacing: 7) {
                settingGroup {
                    setting("Open at login", "power", isOn: Binding(get: { launchAtLogin }, set: changeLoginItem))
                    rule
                    setting("Show in Dock", "dock.rectangle", isOn: $preferences.options.showInDock)
                    rule
                    setting("Remember search while unlocked", "magnifyingglass", isOn: $preferences.options.rememberSearch)
                    rule
                    setting("Close panel after copying", "rectangle.portrait.and.arrow.right", isOn: $preferences.options.closeAfterCopy)
                }
                if let loginItemMessage {
                    Button(loginItemMessage) { SMAppService.openSystemSettingsLoginItems() }
                        .buttonStyle(.link).font(.caption)
                }
            }
            passwordManagers
        }
    }

    private var passwordManagers: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                heading("Password manager")
                Spacer()
                Menu("Setup guides") {
                    ForEach(model.registry.descriptors) { provider in
                        Button { NSWorkspace.shared.open(provider.setupURL) } label: {
                            Label {
                                Text(provider.name)
                            } icon: {
                                model.artwork.logo(for: provider, size: 16)
                            }
                        }
                    }
                }.fixedSize().controlSize(.small)
                Button {
                    checkInstallations()
                    checks += 1
                } label: {
                    Image(systemName: "arrow.clockwise").symbolEffect(.bounce, value: checks)
                }
                .controlSize(.small).help("Check installations").accessibilityLabel("Check installations")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 206), spacing: 10)], spacing: 8) {
                ForEach(model.registry.descriptors) { provider in
                    providerChoice(provider)
                }
            }
            .disabled(model.operation != nil)
            Text("Changing password managers locks QuickVault.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func providerChoice(_ provider: ProviderDescriptor) -> some View {
        let selected = provider.id == model.providerID
        let installed = selected ? model.installed : installedIDs.contains(provider.id)
        let status = installed ? "CLI installed" : "Setup required"
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            model.switchProvider(provider.id)
        } label: {
            HStack(spacing: 10) {
                model.artwork.logo(for: provider, size: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text(provider.name).font(.system(size: 13, weight: .medium))
                    Text(status).font(.caption).foregroundStyle(.secondary)
                }.lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15)).foregroundStyle(selected ? .primary : .tertiary)
            }
            .padding(.horizontal, 13).frame(height: 58)
            .background(.primary.opacity(selected ? 0.065 : 0.03), in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(selected ? 0.8 : 0.10), lineWidth: selected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain).help(provider.name + " · " + status)
        .accessibilityLabel(provider.name).accessibilityValue(status)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var keyboard: some View {
        Group {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    heading("Global shortcuts")
                    Spacer()
                    Button("Reset to defaults") {
                        shortcuts.cancelRecording()
                        shortcuts.assign(nil, to: .lock)
                        shortcuts.assign(GlobalAction.toggle.standard, to: .toggle)
                    }.controlSize(.small)
                }
                settingGroup {
                    ForEach(GlobalAction.allCases, id: \.self) { action in
                        HStack {
                            Text(action.title)
                            Spacer()
                            ShortcutRecorder(shortcuts: shortcuts, action: action)
                        }.frame(height: 44).padding(.horizontal, 13)
                        if action == .toggle { Divider().padding(.leading, 13) }
                    }
                }
                let error = shortcuts.errors[shortcuts.recording ?? .toggle] ?? shortcuts.errors[.lock]
                Text(error ?? (shortcuts.recording == nil
                               ? "Click a shortcut to change it. Global shortcuts work in any app."
                               : "Press two modifiers and a letter, number or Space. Esc cancels."))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            VStack(alignment: .leading, spacing: 8) {
                heading("In QuickVault")
                settingGroup {
                    shortcut("Copy password", "↩", "Copy username", "⌘U")
                    shortcut("Copy email", "⌘E", "Login details", "⌘K")
                    shortcut("Select login", "↑  ↓", "Focus search", "⌘F")
                    shortcut("Refresh", "⌘R", "Lock", "⌘L")
                    shortcut("Back or close", "esc", "Settings", "⌘,", last: true)
                }
            }
        }
    }

    private var security: some View {
        Group {
            HStack(spacing: 14) {
                Image(systemName: "touchid").font(.system(size: 31, weight: .light))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Device authentication").font(.headline)
                    Text("Unlock with Touch ID or your Mac password.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button(model.unlocked ? "Lock now" : "Locked") { model.lock() }.disabled(!model.unlocked)
            }.frame(height: 48)
            VStack(alignment: .leading, spacing: 7) {
                heading("Protection")
                settingGroup {
                    interval("Lock after", symbol: "lock", values: VaultOptions.lockIntervals,
                             selection: $preferences.options.lockAfter)
                    rule
                    interval("Clear clipboard after", symbol: "clipboard", values: VaultOptions.clearIntervals,
                             selection: $preferences.options.clearAfter)
                }
                Text("Lock time starts when you unlock. Locking also clears a QuickVault copy if the clipboard hasn’t changed.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 7) {
                let provider = model.provider.descriptor
                HStack(spacing: 6) {
                    model.artwork.logo(for: provider, size: 18)
                    heading(provider.name)
                }
                if provider.supportsCatalogueResume {
                    settingGroup {
                        setting("Keep login titles in memory for faster reopening", "bolt", isOn: $preferences.options.fastResume)
                    }
                    Text("After a timeout, unlock again to reuse the list for the same account. The list expires after 30 minutes. Manual lock and sleep clear it immediately.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("QuickVault clears the login list when it locks and reloads it after you unlock.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func heading(_ label: String) -> some View {
        Text(label).font(.system(size: 13, weight: .semibold))
    }
    private var rule: some View { Divider().padding(.leading, 45) }

    private func settingGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .background(.primary.opacity(0.037), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)))
    }

    private func setting(_ label: String, _ symbol: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).frame(width: 23).foregroundStyle(.secondary)
            Text(label)
            Spacer()
            Toggle(label, isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
                .tint(Color(white: 0.42))
        }.padding(.horizontal, 13).frame(height: 38)
    }

    private func interval(_ label: String, symbol: String, values: [Int], selection: Binding<Int>) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).frame(width: 23).foregroundStyle(.secondary)
            Text(label)
            Spacer()
            Picker(label, selection: selection) {
                ForEach(values, id: \.self) { seconds in Text(VaultOptions.duration(seconds)).tag(seconds) }
            }.labelsHidden().fixedSize()
        }.padding(.horizontal, 13).frame(height: 44)
    }

    private func shortcut(_ a: String, _ keyA: String, _ b: String, _ keyB: String, last: Bool = false) -> some View {
        HStack(spacing: 30) {
            HStack { Text(a); Spacer(); KeyCap(keyA) }
            HStack { Text(b); Spacer(); KeyCap(keyB) }
        }.frame(height: 39).padding(.horizontal, 13)
            .overlay(alignment: .bottom) { if !last { Divider().padding(.horizontal, 13) } }
    }

    private func checkInstallations() {
        model.checkInstallation()
        if pane == .general { installedIDs = model.registry.installedIDs }
    }

    private func updateState() {
        checkInstallations()
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled || status == .requiresApproval
        loginItemMessage = status == .requiresApproval ? "Approve in Login Items…" : nil
    }

    private func changeLoginItem(_ enabled: Bool) {
        do {
            if enabled && SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            else if !enabled && SMAppService.mainApp.status != .notRegistered { try SMAppService.mainApp.unregister() }
            loginItemMessage = nil
            updateState()
        } catch {
            updateState()
            loginItemMessage = "Unable to change this setting. Open Login Items…"
        }
    }
}

struct KeyCap: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 5).frame(minWidth: 21, minHeight: 19)
            .background(.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.07)))
            .accessibilityHidden(true)
    }
}

private struct AppearanceSample: View {
    let style: VaultAppearance
    let selected: Bool
    var body: some View {
        ZStack {
            sample(dark: style == .dark)
            if style == .system {
                sample(dark: true).mask(GeometryReader { geo in
                    Rectangle().offset(x: geo.size.width / 2)
                })
            }
        }
        .frame(height: 57)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .padding(3)
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(selected ? 0.86 : 0.08), lineWidth: selected ? 2 : 1))
        .accessibilityHidden(true)
    }

    private func sample(dark: Bool) -> some View {
        ZStack {
            LinearGradient(colors: dark ? [.init(white: 0.38), .init(white: 0.18)] : [.init(white: 0.91), .init(white: 0.76)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 4) {
                HStack(spacing: 2) {
                    ForEach(0..<3) { _ in Circle().frame(width: 3, height: 3) }
                    Spacer()
                }
                ForEach(0..<2) { _ in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).frame(width: 7, height: 7)
                        Capsule().frame(height: 3)
                    }
                }
            }
            .foregroundStyle(dark ? Color.white.opacity(0.52) : Color.black.opacity(0.35))
            .padding(6).frame(width: 78, height: 39)
            .background(dark ? Color(white: 0.13) : Color(white: 0.98), in: RoundedRectangle(cornerRadius: 6))
            .shadow(color: .black.opacity(0.17), radius: 3, y: 2)
        }
    }
}
