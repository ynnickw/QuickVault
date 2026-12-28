import AppKit
import SwiftUI
import QuickVaultCore

extension VaultModel {
    public var panelSize: NSSize {
        if !installed { return NSSize(width: 340, height: 224) }
        if !unlocked { return NSSize(width: 320, height: status == nil ? 134 : 166) }
        if account == nil && operation != .connecting { return NSSize(width: 360, height: accounts.isEmpty ? 172 : 274) }
        return NSSize(width: 432, height: 438)
    }
}

public struct QuickVaultView: View {
    @ObservedObject var model: VaultModel
    @ObservedObject private var icons: ProjectIcons
    @FocusState private var searchFocused: Bool
    @State private var showingDetails = false
    private let onDismiss: () -> Void
    private let onOpenSettings: () -> Void
    private let onResize: (NSSize) -> Void

    @MainActor public init(model: VaultModel, icons: ProjectIcons? = nil,
                showingDetails: Bool = false, onDismiss: @escaping () -> Void = {},
                onResize: @escaping (NSSize) -> Void = { _ in },
                onOpenSettings: @escaping () -> Void = {}) {
        self.model = model
        self.icons = icons ?? ProjectIcons()
        self._showingDetails = State(initialValue: showingDetails)
        self.onDismiss = onDismiss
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
        .background(panelCommands)
        .tint(.primary)
        .onExitCommand(perform: escape)
        .onChange(of: model.operation) { _, operation in
            if operation == nil && !showingDetails { focusSearch() }
        }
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

    // A closed SwiftUI Menu in an AppKit popover doesn't register key equivalents.
    // Keep these commands mounted even when a message replaces the footer.
    private var panelCommands: some View {
        Group {
            Button("Back or close", action: escape).keyboardShortcut(.cancelAction)
            Button("Settings…", action: onOpenSettings).keyboardShortcut(",").disabled(model.operation != nil)
            if model.account != nil && model.operation == nil {
                Button("Focus search") { focusAndSelectSearch() }.keyboardShortcut("f")
                Button("Refresh logins") { model.refresh() }.keyboardShortcut("r")
                if !showingDetails, let current = active {
                    Button("Login details", action: showCurrentDetails).keyboardShortcut("k")
                    ForEach(current.fields, id: \.self) { field in
                        Button("Copy \(field.rawValue)") { copyActive(field) }.copyShortcut(field)
                    }
                }
            }
        }
        .frame(width: 0, height: 0).clipped().accessibilityHidden(true)
    }

    private func escape() {
        if model.operation?.isCopying == true { model.cancelCopy() }
        else if model.operation != nil { return }
        else if showingDetails { backToSearch() }
        else if !model.query.isEmpty { model.query = ""; focusSearch() }
        else { onDismiss() }
    }

    private func backToSearch() {
        showingDetails = false
        focusSearch()
    }

    private func focusAndSelectSearch() {
        backToSearch()
        DispatchQueue.main.async {
            guard searchFocused, let editor = NSApp.keyWindow?.firstResponder as? NSTextView,
                  editor.isFieldEditor, editor.string == model.query else { return }
            editor.selectAll(nil)
        }
    }

    private var provider: ProviderDescriptor { model.provider.descriptor }

    private func providerLabel(size: CGFloat) -> some View {
        HStack(spacing: 5) {
            model.artwork.logo(for: provider, size: size)
            Text(provider.name).lineLimit(1)
        }
    }

    private var menu: some View {
        Menu {
            if let current = model.account {
                Text(provider.name + " · " + current.label)
                if model.accounts.count > 1 {
                    Menu("Switch account") {
                        ForEach(model.accounts) { account in
                            Button(account.label) { model.chooseAccount(account) }
                                .disabled(model.operation != nil || current == account)
                        }
                    }
                }
                Button("Focus search") { focusAndSelectSearch() }
                    .keyboardShortcut("f").disabled(model.operation != nil)
                Button("Refresh logins") { model.refresh() }
                    .keyboardShortcut("r").disabled(model.operation != nil)
                Button("Lock QuickVault") { model.lock() }.keyboardShortcut("l")
                Divider()
            }
            Button("Settings…") { onOpenSettings() }
                .keyboardShortcut(",").disabled(model.operation != nil)
            Button {
                let app = provider.appBundleID.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
                NSWorkspace.shared.open(app ?? provider.setupURL)
            } label: {
                Label {
                    Text(provider.appBundleID == nil ? "\(provider.name) setup guide" : "Open \(provider.name)")
                } icon: {
                    model.artwork.logo(for: provider, size: 16)
                }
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
                if let icon = model.artwork.appIcon {
                    Image(nsImage: icon).resizable().frame(width: 46, height: 46).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("QuickVault").font(.system(size: 15, weight: .semibold))
                    providerLabel(size: 14).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                menu
            }
            if !model.installed {
                Text(provider.setupInstructions)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Setup guide") { NSWorkspace.shared.open(provider.setupURL) }
                    Spacer()
                    Button("Check again") { model.checkInstallation() }
                }
            } else {
                Button { model.unlock() } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "touchid").font(.system(size: 16))
                        Text(model.operation == nil ? "Unlock QuickVault" : "Authenticating…").fontWeight(.medium)
                        Spacer()
                        Image(systemName: "return").font(.caption.weight(.medium)).opacity(0.65)
                    }
                    .padding(.horizontal, 13).frame(height: 37)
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
                providerLabel(size: 20).font(.headline)
                Spacer()
                lockButton
                menu
            }
            if model.accounts.isEmpty {
                Text(model.status ?? "Connect your account to continue.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Setup guide") { NSWorkspace.shared.open(provider.setupURL) }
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
        .menuStyle(.borderlessButton).frame(maxWidth: 133, alignment: .trailing)
        .foregroundStyle(.secondary).disabled(model.operation != nil)
        .accessibilityLabel("Filter by project")
    }

    private var search: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                model.artwork.logo(for: provider, size: 20).help(provider.name)
                TextField("Search \(provider.name)", text: $model.query)
                    .textFieldStyle(.plain).font(.system(size: 16)).focused($searchFocused)
                    .onSubmit { copyActive(.password) }
                    .onKeyPress(.downArrow) { moveSelection(by: 1) }
                    .onKeyPress(.upArrow) { moveSelection(by: -1) }
                    .onAppear { focusSearch() }
                    .accessibilityLabel("Search \(provider.name) logins and projects")
                    .disabled(model.operation?.isCopying == true)
                if !model.query.isEmpty {
                    Button { model.query = ""; focusSearch() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain).accessibilityLabel("Clear search").disabled(model.operation != nil)
                }
                projectPicker
                menu
            }.frame(height: 53).padding(.horizontal, 16)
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

    private func showCurrentDetails() {
        if let active { showDetails(active) }
    }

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
                }.padding(.horizontal, 7).padding(.vertical, 6)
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
        let label = LoginLabel(item)
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: backToSearch) {
                    Label("Logins", systemImage: "chevron.left").frame(height: 30).contentShape(Rectangle())
                }.buttonStyle(.plain).keyboardShortcut("[").help("Back to search (Esc)")
                Spacer()
                menu
            }
            .overlay(Text("Login details").font(.headline))
            .frame(height: 53).padding(.horizontal, 16)
            Divider()
            Spacer(minLength: 8)
            VStack(spacing: 6) {
                Button { icons.choose(for: item.vaultName) } label: {
                    ProjectAvatar(name: item.vaultName, image: icons.image(for: item.vaultName), size: 44)
                }
                .buttonStyle(.plain).help("Change project icon…")
                .accessibilityLabel("Change project icon for \(item.vaultName)")
                Text(([item.vaultName] + item.domains.prefix(1)).joined(separator: " · "))
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                Text(label.service).font(.system(size: 17, weight: .semibold)).lineLimit(2)
                    .multilineTextAlignment(.center).textSelection(.enabled).help(item.title)
                if let email = label.shownEmail {
                    Button { model.copyShownEmail(item) } label: {
                        HStack(spacing: 5) {
                            Text(email).lineLimit(1).truncationMode(.middle)
                            Image(systemName: "doc.on.doc").font(.caption)
                        }
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help("Copy displayed address").accessibilityLabel("Copy displayed address \(email)")
                } else if let subtitle = label.subtitle, subtitle != item.domains.first {
                    Text(subtitle).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            .padding(.horizontal, 20)
            .disabled(model.operation != nil)
            Spacer(minLength: 8)
            VStack(spacing: 0) {
                ForEach(item.fields, id: \.self) { field in
                    Button { model.quickCopy(field, item: item) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: field.symbol).frame(width: 20).foregroundStyle(.secondary)
                            Text("Copy \(field.rawValue)")
                            Spacer()
                            KeyCap(field.shortcut).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 13).frame(height: 43).contentShape(Rectangle())
                    }.buttonStyle(ActionStyle()).copyShortcut(field)
                    if field != item.fields.last { Divider().padding(.leading, 43) }
                }
            }
            .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)))
            .disabled(model.operation != nil)
            .padding(.horizontal, 17).padding(.bottom, 17)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if case .copying(let field) = model.operation {
                ProgressView().controlSize(.small)
                Text("Copying \(field.rawValue)…")
                Spacer()
                Button("Cancel") { model.cancelCopy() }.controlSize(.small)
            } else if let status = model.status, model.isError {
                Image(systemName: "exclamationmark.circle")
                Text(status).lineLimit(3)
                Spacer(minLength: 0)
                Button { model.dismissMessage() } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).accessibilityLabel("Dismiss message")
            } else if model.operation == .loading || model.operation == .connecting {
                if !model.filtered.isEmpty {
                    ProgressView().controlSize(.small)
                    Text("Refreshing logins…")
                }
            } else if showingDetails {
                if let status = model.status {
                    Label(status, systemImage: "checkmark")
                } else {
                    Label("Clipboard clears after \(model.clipboardDuration)", systemImage: "clock")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                lockButton
            } else if let active {
                if let status = model.status {
                    Label(status, systemImage: "checkmark")
                } else {
                    Button(action: showCurrentDetails) {
                        HStack(spacing: 5) { Text("Details"); KeyCap("⌘K") }
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityLabel("Login details")
                }
                Spacer(minLength: 0)
                ForEach(CredentialField.allCases.reversed().filter(active.fields.contains), id: \.self) { field in
                    Button { copyActive(field) } label: {
                        HStack(spacing: 5) {
                            Text(field == .password ? "Copy password" : field.title)
                            KeyCap(field.shortcut)
                        }.frame(height: 30).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(field == .password ? .primary : .secondary)
                    .accessibilityLabel("Copy " + field.rawValue)
                }
            } else {
                Text(provider.name).foregroundStyle(.secondary)
                Spacer()
                lockButton
            }
        }
        .font(.system(size: 11.5)).lineLimit(1).padding(.horizontal, 15)
        .frame(maxWidth: .infinity, minHeight: model.isError ? 56 : 42, alignment: .leading)
    }

    private func focusSearch() {
        guard model.unlocked else { return }
        searchFocused = true
    }

    private func copyActive(_ field: CredentialField) {
        guard let active else { return }
        model.quickCopy(field, item: active)
    }

    private func moveSelection(by delta: Int) -> KeyPress.Result {
        // AppKit delivers field-editor arrows during a SwiftUI update.
        DispatchQueue.main.async {
            let items = model.filtered
            guard !items.isEmpty, model.operation == nil else { return }
            let index = model.selected.flatMap { items.firstIndex(of: $0) } ?? 0
            model.selected = items[max(0, min(index + delta, items.count - 1))]
        }
        return .handled
    }
}

private struct ActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: ButtonStyle.Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .background(.primary.opacity(configuration.isPressed ? 0.12 : hovering ? 0.06 : 0),
                            in: RoundedRectangle(cornerRadius: 9))
                .onHover { hovering = $0 }
        }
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

    private func serviceTitle(_ title: String) -> Text {
        let parts = title.components(separatedBy: " · ")
        guard let first = parts.first, parts.count > 1 else { return Text(title) }
        return Text(first) + Text(" · " + parts.dropFirst().joined(separator: " · "))
            .font(.system(size: 12)).foregroundColor(.secondary)
    }

    var body: some View {
        let label = LoginLabel(item)
        HStack(spacing: 11) {
            Button(action: details) {
                ProjectAvatar(name: item.vaultName, image: icon, size: 31)
            }
            .accessibilityLabel("Details for \(item.title) in \(item.vaultName)")
            .help("Login details · \(item.title)")
            VStack(alignment: .leading, spacing: 0) {
                Button(action: copyPassword) {
                    HStack(spacing: 4) {
                        serviceTitle(label.service).font(.system(size: 13.5, weight: .medium))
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
                        .frame(height: 42).contentShape(Rectangle())
                }
                .layoutPriority(1)
                .help("Login details · \(item.title)")
            }
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 54)
        .background(Color.primary.opacity(selected ? 0.085 : hovering ? 0.045 : 0),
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
