import AppKit
import SwiftUI
import QuickVaultCore

extension VaultModel {
    public var panelSize: NSSize {
        if !installed { return NSSize(width: 340, height: 224) }
        if !unlocked { return NSSize(width: 308, height: status == nil ? 126 : 158) }
        if account == nil && operation != .connecting { return NSSize(width: 360, height: accounts.isEmpty ? 172 : 274) }
        return NSSize(width: 394, height: 406)
    }
}

public struct QuickVaultView: View {
    @ObservedObject var model: VaultModel
    @FocusState private var searchFocused: Bool
    @State private var showingDetails = false
    private let icon: NSImage?
    private let onOpenSettings: () -> Void
    private let onResize: (NSSize) -> Void

    public init(model: VaultModel, assets: URL? = Bundle.main.resourceURL?.appendingPathComponent("Providers"),
                showingDetails: Bool = false, onResize: @escaping (NSSize) -> Void = { _ in },
                onOpenSettings: @escaping () -> Void = {}) {
        self.model = model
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
                    .accessibilityLabel("Search logins and vaults")
                if !model.query.isEmpty {
                    Button { model.query = ""; focusSearch() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain).accessibilityLabel("Clear search")
                }
                lockButton
                menu
            }.frame(height: 49).padding(.horizontal, 15)
            Divider()
            HStack(spacing: 8) {
                Menu {
                    Button("All vaults") { model.vaultID = nil }
                    ForEach(model.vaults, id: \.id) { vault in
                        Button(vault.name) { model.vaultID = vault.id }
                    }
                } label: {
                    Text(model.vaults.first { $0.id == model.vaultID }?.name ?? "All vaults")
                        .font(.callout.weight(.medium)).lineLimit(1)
                }.menuStyle(.borderlessButton).fixedSize()
                Button { model.favoritesOnly.toggle() } label: {
                    Image(systemName: model.favoritesOnly ? "star.fill" : "star")
                        .frame(width: 24, height: 24)
                }.buttonStyle(.plain).help("Favorites only").accessibilityLabel("Favorites only")
                Spacer()
                if model.operation == .loading || model.operation == .connecting {
                    ProgressView().controlSize(.small)
                } else {
                    Text("\(model.filtered.count)").monospacedDigit().font(.caption)
                }
                Button { model.refresh() } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 22, height: 26)
                }.buttonStyle(.plain).disabled(model.operation != nil)
                    .help("Refresh logins (⌘R)").accessibilityLabel("Refresh logins")
            }.foregroundStyle(.secondary).frame(height: 35).padding(.horizontal, 15)
            if model.filtered.isEmpty {
                VStack(spacing: 10) {
                    if model.operation == .loading || model.operation == .connecting {
                        Text(model.operation?.message ?? "")
                    } else if model.isError {
                        Button("Retry") { model.refresh() }
                    } else {
                        Image(systemName: "magnifyingglass").font(.title2)
                        Text("No matching logins")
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
                        HStack(spacing: 0) {
                            Button {
                                model.selected = item
                                showingDetails = true
                            } label: {
                                LoginTitle(item: item)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .frame(height: 46).contentShape(Rectangle())
                            }.buttonStyle(.plain).help(item.title)
                            ForEach(CredentialField.allCases.reversed().filter(item.fields.contains), id: \.self) { field in
                                CopyButton(item: item, field: field, model: model)
                            }
                        }
                        .disabled(model.operation != nil)
                        .padding(.leading, 10).padding(.trailing, 5)
                        .background(active == item ? Color.primary.opacity(0.085) : .clear,
                                    in: RoundedRectangle(cornerRadius: 8))
                        .id(item.id)
                    }
                }.padding(.horizontal, 6).padding(.bottom, 5)
            }
            .onChange(of: active?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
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
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title).font(.headline).lineLimit(4)
                if !item.title.hasPrefix(item.vaultName + " · ") || !item.domains.isEmpty {
                    Text(([item.vaultName] + item.domains.prefix(1)).joined(separator: " · "))
                        .font(.callout).foregroundStyle(.secondary).lineLimit(1)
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
        HStack(spacing: 12) {
            if case .copying(let field) = model.operation {
                ProgressView().controlSize(.small)
                Text("Copying \(field.rawValue)…")
            } else if let status = model.status {
                Image(systemName: model.isError ? "exclamationmark.circle" : "checkmark")
                Text(status).lineLimit(3)
            } else if showingDetails {
                Text("Clipboard clears after 30 seconds")
            } else if let active {
                ForEach(CredentialField.allCases.filter(active.fields.contains), id: \.self) { field in
                    Button { copyActive(field) } label: {
                        HStack(spacing: 4) {
                            Text(field.shortcut).fontWeight(.medium).foregroundStyle(.primary)
                            Text(field.title)
                        }.frame(height: 29).contentShape(Rectangle())
                    }.buttonStyle(.plain).copyShortcut(field)
                        .accessibilityLabel("Copy " + field.rawValue)
                }
            }
        }
        .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: model.isError ? 56 : 34, alignment: .leading)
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

private struct LoginTitle: View {
    let item: VaultItem

    var body: some View {
        let parts = item.title.components(separatedBy: " · ")
        let projectFirst = parts.count >= 3 && parts.first == item.vaultName
        let title = projectFirst ? parts.dropFirst().dropLast().joined(separator: " · ") : item.title
        let subtitle = projectFirst ? item.vaultName + " · " + (parts.last ?? "")
            : ([item.vaultName] + item.domains.prefix(1)).joined(separator: " · ")
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                if item.favorite { Image(systemName: "star.fill").font(.caption2) }
                Text(title).fontWeight(.medium)
            }
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }.lineLimit(1).truncationMode(.middle)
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

private struct CopyButton: View {
    let item: VaultItem
    let field: CredentialField
    @ObservedObject var model: VaultModel
    @State private var hovered = false

    var body: some View {
        Button { model.quickCopy(field, item: item) } label: {
            Image(systemName: field.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovered ? .primary : .secondary)
                .frame(width: 30, height: 28)
                .background(hovered ? Color.primary.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovered = $0 }
        .help("Copy \(field.rawValue) (\(field.shortcut))")
        .accessibilityLabel("Copy \(field.rawValue) for \(item.title)")
    }
}
