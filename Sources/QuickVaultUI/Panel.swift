import AppKit
import SwiftUI
import QuickVaultCore

extension VaultModel {
    public var panelSize: NSSize {
        if !installed { return NSSize(width: 340, height: 224) }
        if !unlocked { return NSSize(width: 308, height: status == nil ? 126 : 158) }
        if account == nil && operation != .connecting { return NSSize(width: 360, height: accounts.isEmpty ? 172 : 274) }
        return NSSize(width: 408, height: 410)
    }
}

public struct QuickVaultView: View {
    @ObservedObject var model: VaultModel
    @ObservedObject private var icons: ProjectIcons
    @FocusState private var searchFocused: Bool
    @State private var showingDetails = false
    private let icon: NSImage?
    private let onOpenSettings: () -> Void
    private let onResize: (NSSize) -> Void

    @MainActor public init(model: VaultModel, assets: URL? = Bundle.main.resourceURL?.appendingPathComponent("Providers"),
                icons: ProjectIcons? = nil,
                showingDetails: Bool = false, onResize: @escaping (NSSize) -> Void = { _ in },
                onOpenSettings: @escaping () -> Void = {}) {
        self.model = model
        self.icons = icons ?? ProjectIcons()
        self._showingDetails = State(initialValue: showingDetails)
        self.icon = assets.flatMap { NSImage(contentsOf: $0.deletingLastPathComponent().appendingPathComponent("QuickVault.png")) }
        self.onResize = onResize
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        VStack(spacing: 0) {
            if !model.installed || !model.unlocked {
                welcome
            } else if model.account == nil && model.operation != .connecting {
                accountSelection
            } else {
                if showingDetails, let item = model.selected {
                    detail(item)
                } else {
                    search
                }
                Divider()
                footer
            }
        }
        .frame(width: model.panelSize.width, height: model.panelSize.height)
        .background(.regularMaterial)
        .tint(.primary)
        .onChange(of: model.panelSize) { _, size in onResize(size) }
        .onChange(of: model.opening) { _, _ in
            showingDetails = false
            focusSearch()
        }
        .onChange(of: model.selected) { _, item in
            if item == nil { showingDetails = false }
        }
        .onChange(of: model.unlocked) { _, unlocked in
            if !unlocked { showingDetails = false }
        }
    }

    private var menu: some View {
        Menu {
            if let current = model.account {
                Text(model.provider.descriptor.name + " · " + current.label)
                if model.accounts.count > 1 {
                    Menu("Switch account") {
                        ForEach(model.accounts) { account in
                            Button(account.label) { model.chooseAccount(account) }
                                .disabled(model.operation != nil || current == account)
                        }
                    }
                }
                Button("Refresh logins") { model.refresh() }
                    .keyboardShortcut("r").disabled(model.operation != nil)
                if !showingDetails {
                    Button("Lock QuickVault") { model.lock() }.keyboardShortcut("l")
                }
                Divider()
            }
            Button("Settings…") { onOpenSettings() }
                .keyboardShortcut(",").disabled(model.operation != nil)
            Button("Open " + model.provider.descriptor.name) {
                let provider = model.provider.descriptor
                NSWorkspace.shared.open(NSWorkspace.shared.urlForApplication(withBundleIdentifier: provider.appBundleID)
                                        ?? provider.setupURL)
            }
            Divider()
            Button("Quit QuickVault") { model.lock(); NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 16))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .foregroundStyle(.secondary)
        .accessibilityLabel("QuickVault menu")
    }

    private var welcome: some View {
        VStack(spacing: 12) {
            HStack(spacing: 9) {
                if let icon {
                    Image(nsImage: icon).resizable().frame(width: 46, height: 46).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("QuickVault").font(.system(size: 15, weight: .semibold))
                    Text(model.provider.descriptor.name).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                menu
            }
            if !model.installed {
                Text(model.provider.descriptor.setupInstructions)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Setup guide") { NSWorkspace.shared.open(model.provider.descriptor.setupURL) }
                    Spacer()
                    Button("Check again") { model.checkInstallation() }
                }
            } else {
                Button { model.unlock() } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "touchid").font(.system(size: 16))
                        Text(model.operation == nil ? "Unlock" : "Authenticating…").fontWeight(.medium)
                        Spacer()
                        Image(systemName: "return").font(.caption.weight(.medium)).opacity(0.65)
                    }
                    .padding(.horizontal, 13).frame(height: 35)
                    .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                    .background(.primary, in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).keyboardShortcut(.return, modifiers: [])
                .disabled(model.operation != nil)
                .help("Unlock with Touch ID or your Mac password")
                if let status = model.status {
                    Text(status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }.padding(.horizontal, 17)
    }

    private var lockButton: some View {
        Button { model.lock() } label: { Image(systemName: "lock").frame(width: 24, height: 26) }
            .buttonStyle(.plain).keyboardShortcut("l")
            .help("Lock QuickVault (⌘L)").accessibilityLabel("Lock QuickVault")
    }

    private var accountSelection: some View {
        VStack(spacing: 14) {
            HStack {
                Text(model.provider.descriptor.name).font(.headline)
                Spacer()
                lockButton
                menu
            }
            if model.accounts.isEmpty {
                Text(model.status ?? "Connect your account to continue.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Setup guide") { NSWorkspace.shared.open(model.provider.descriptor.setupURL) }
                    Button("Retry") { model.refresh() }
                }
            } else {
                ScrollView {
                    ForEach(model.accounts) { account in
                        Button { model.chooseAccount(account) } label: {
                            HStack {
                                Text(account.label).lineLimit(2)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }.padding(10).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }.padding(16)
    }

    private var projectPicker: some View {
        let current = model.vaults.first { $0.id == model.vaultID }
        return Menu {
            Picker("Project", selection: $model.vaultID) {
                Text("All projects").tag(String?.none)
                ForEach(model.vaults, id: \.id) { vault in
                    Label {
                        Text(vault.name)
                    } icon: {
                        if let image = icons.image(for: vault.name) {
                            Image(nsImage: image)
                        } else {
                            Image(systemName: "person.crop.circle")
                        }
                    }.tag(Optional(vault.id))
                }
            }.pickerStyle(.inline)
            Divider()
            Toggle("Favorites only", isOn: $model.favoritesOnly)
            if let current {
                Button("Change project icon…") { icons.choose(for: current.name) }
            }
        } label: {
            Text((model.favoritesOnly ? "★ " : "") + (current?.name ?? "All projects"))
                .font(.callout.weight(.medium)).lineLimit(1)
        }
        .menuStyle(.borderlessButton).fixedSize()
        .foregroundStyle(.secondary).disabled(model.operation != nil)
    }

    private var search: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 15)).foregroundStyle(.secondary)
                TextField("Search logins", text: $model.query)
                    .textFieldStyle(.plain).font(.system(size: 15)).focused($searchFocused)
                    .onSubmit { copyActive(.password) }
                    .onKeyPress(.downArrow) { moveSelection(by: 1); return .handled }
                    .onKeyPress(.upArrow) { moveSelection(by: -1); return .handled }
                    .onAppear { focusSearch() }
                    .accessibilityLabel("Search logins and projects")
                    .disabled(model.operation?.isCopying == true)
                if !model.query.isEmpty {
                    Button { model.query = ""; focusSearch() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain).accessibilityLabel("Clear search").disabled(model.operation != nil)
                }
                projectPicker
                menu
            }.frame(height: 49).padding(.horizontal, 15)
            Divider()
            if model.filtered.isEmpty {
                VStack(spacing: 10) {
                    if model.operation == .loading || model.operation == .connecting {
                        ProgressView().controlSize(.small)
                        Text(model.operation?.message ?? "")
                    } else if model.isError {
                        Button("Retry") { model.refresh() }
                    } else {
                        Image(systemName: "magnifyingglass").font(.title2)
                        Text("No matching logins")
                        if model.favoritesOnly || model.vaultID != nil || !model.query.isEmpty {
                            Button("Clear filters") {
                                model.query = ""
                                model.vaultID = nil
                                model.favoritesOnly = false
                                focusSearch()
                            }
                        }
                    }
                }.foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                results
            }
        }
    }

    private var active: VaultItem? { model.selected ?? model.filtered.first }

    private var results: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(model.filtered) { item in
                        LoginRow(item: item, icon: icons.image(for: item.vaultName), selected: active == item,
                                 showProjectName: model.vaultID == nil,
                                 copyPassword: { model.quickCopy(.password, item: item) },
                                 copyEmail: { model.copyShownEmail(item) },
                                 details: { showDetails(item) })
                        .contextMenu {
                            ForEach(item.fields, id: \.self) { field in
                                Button("Copy \(field.rawValue)") { model.quickCopy(field, item: item) }
                            }
                            Divider()
                            Button("Login details") { showDetails(item) }
                            Button("Change project icon…") { icons.choose(for: item.vaultName) }
                        }
                        .disabled(model.operation != nil)
                        .id(item.id)
                    }
                }.padding(.horizontal, 6).padding(.vertical, 5)
            }
            .onChange(of: active?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private func showDetails(_ item: VaultItem) {
        guard model.operation == nil, model.filtered.contains(item) else { return }
        model.selected = item
        showingDetails = true
    }

    private func detail(_ item: VaultItem) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button { showingDetails = false } label: { Label("Back", systemImage: "chevron.left") }
                    .buttonStyle(.plain).keyboardShortcut("[")
                Spacer()
                lockButton
                menu
            }
            HStack(spacing: 10) {
                ProjectAvatar(name: item.vaultName, image: icons.image(for: item.vaultName), size: 38)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title).font(.headline).lineLimit(4)
                    if !item.title.components(separatedBy: " · ").contains(item.vaultName) || !item.domains.isEmpty {
                        Text(([item.vaultName] + item.domains.prefix(1)).joined(separator: " · "))
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            VStack(spacing: 0) {
                ForEach(item.fields, id: \.self) { field in
                    Button { model.quickCopy(field, item: item) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: field.symbol).frame(width: 20)
                            Text("Copy \(field.rawValue)")
                            Spacer()
                            Text(field.shortcut).foregroundStyle(.secondary)
                        }.padding(12).contentShape(Rectangle())
                    }.buttonStyle(.plain).copyShortcut(field)
                    if field != item.fields.last { Divider().padding(.leading, 42) }
                }
            }
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
            .disabled(model.operation != nil)
            Spacer(minLength: 0)
        }.padding(16)
        .onExitCommand { showingDetails = false }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if case .copying(let field) = model.operation {
                ProgressView().controlSize(.small)
                Text("Copying \(field.rawValue)…")
                Spacer()
                Button("Cancel") { model.cancelCopy() }.keyboardShortcut(.cancelAction)
            } else if let status = model.status {
                Image(systemName: model.isError ? "exclamationmark.circle" : "checkmark")
                Text(status).lineLimit(3)
            } else if showingDetails {
                Text("Clipboard clears after 30 seconds")
            } else if let active {
                ForEach(CredentialField.allCases.reversed().filter(active.fields.contains), id: \.self) { field in
                    if field == .password { Spacer(minLength: 0) }
                    Button { copyActive(field) } label: {
                        HStack(spacing: 4) {
                            Text(field == .password ? "Copy password" : field.title)
                            Text(field.shortcut).fontWeight(.medium).foregroundStyle(.secondary)
                        }.frame(height: 29).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(field == .password ? .primary : .secondary).copyShortcut(field)
                        .accessibilityLabel("Copy " + field.rawValue)
                }
            }
        }
        .font(.system(size: 11.5)).padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: model.isError ? 56 : 38, alignment: .leading)
    }

    private func focusSearch() {
        guard model.unlocked else { return }
        searchFocused = true
    }

    private func copyActive(_ field: CredentialField) {
        guard let active else { return }
        model.quickCopy(field, item: active)
    }

    private func moveSelection(by delta: Int) {
        let items = model.filtered
        guard !items.isEmpty, model.operation == nil else { return }
        let index = model.selected.flatMap { items.firstIndex(of: $0) } ?? 0
        model.selected = items[max(0, min(index + delta, items.count - 1))]
    }
}

private struct LoginRow: View {
    let item: VaultItem
    let icon: NSImage?
    let selected: Bool
    let showProjectName: Bool
    let copyPassword: () -> Void
    let copyEmail: () -> Void
    let details: () -> Void
    @State private var hovering = false
    @State private var hoveringAddress = false
    @State private var hoveringService = false

    var body: some View {
        let label = LoginLabel(item)
        HStack(spacing: 10) {
            Button(action: details) {
                ProjectAvatar(name: item.vaultName, image: icon)
            }
            .accessibilityLabel("Details for \(item.title) in \(item.vaultName)")
            .help("Login details · \(item.title)")
            VStack(alignment: .leading, spacing: 0) {
                Button(action: copyPassword) {
                    HStack(spacing: 4) {
                        Text(label.service).font(.system(size: 13, weight: .medium))
                        if item.favorite { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(.secondary) }
                        if hoveringService {
                            Image(systemName: "key").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(height: label.subtitle == nil ? 44 : 20, alignment: label.subtitle == nil ? .leading : .bottomLeading)
                    .contentShape(Rectangle())
                }
                .onHover { hoveringService = $0 }
                .help("Copy password · \(item.title)")
                .accessibilityLabel("Copy password for \(item.title)")
                if let email = label.shownEmail {
                    Button(action: copyEmail) {
                        Text(email).underline(hoveringAddress)
                            .foregroundStyle(hoveringAddress ? .primary : .secondary)
                            .frame(height: 20, alignment: .center)
                            .contentShape(Rectangle())
                    }
                    .font(.system(size: 12))
                    .onHover { hoveringAddress = $0 }
                    .help("Copy displayed address · \(email)")
                    .accessibilityLabel("Copy displayed address \(email)")
                } else if let subtitle = label.subtitle {
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary).frame(height: 20)
                }
            }
            .truncationMode(.middle)
            if showProjectName {
                Button(action: details) {
                    Text(item.vaultName).font(.system(size: 11.5)).foregroundStyle(.secondary)
                        .frame(maxWidth: 110, alignment: .trailing).contentShape(Rectangle())
                }
                .fixedSize(horizontal: true, vertical: false)
                .help("Login details · \(item.title)")
            }
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 51)
        .background(Color.primary.opacity(hovering ? 0.105 : selected ? 0.07 : 0),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

private extension View {
    @ViewBuilder func copyShortcut(_ field: CredentialField) -> some View {
        switch field {
        case .password: keyboardShortcut(.return, modifiers: [])
        case .username: keyboardShortcut("u")
        case .email: keyboardShortcut("e")
        }
    }
}

private extension CredentialField {
    var symbol: String {
        switch self {
        case .password: return "key"
        case .username: return "person"
        case .email: return "envelope"
        }
    }
    var shortcut: String {
        switch self {
        case .password: return "↩"
        case .username: return "⌘U"
        case .email: return "⌘E"
        }
    }
}
