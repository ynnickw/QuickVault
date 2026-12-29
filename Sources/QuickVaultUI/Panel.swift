import AppKit
import SwiftUI
import QuickVaultCore

extension VaultModel {
    static let fullPanelSize = NSSize(width: 432, height: 438)

    var showsUnlockPanel: Bool {
        !installed || !unlocked || operation == .connecting || (operation == .loading && items.isEmpty)
    }

    public var panelSize: NSSize {
        if showsUnlockPanel { return NSSize(width: 320, height: 134) }
        if account == nil { return NSSize(width: 360, height: accounts.isEmpty ? 172 : 274) }
        // Keep the search field anchored under the menu bar as results narrow.
        let results = filtered.isEmpty ? 130 : 98 + (filtered.count - 1) * 56 + 8
        let footer = isError ? 57 : (operation == .loading && !filtered.isEmpty ? 43 : 0)
        return NSSize(width: Self.fullPanelSize.width,
                      height: min(Self.fullPanelSize.height, CGFloat(56 + results + footer)))
    }
}

public struct QuickVaultView: View {
    @ObservedObject var model: VaultModel
    @ObservedObject private var icons: ProjectIcons
    @FocusState private var searchFocused: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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

    private var size: NSSize {
        showingDetails && model.selected != nil ? VaultModel.fullPanelSize : model.panelSize
    }

    public var body: some View {
        VStack(spacing: 0) {
            if model.showsUnlockPanel {
                welcome
            } else if model.account == nil {
                accountSelection
            } else {
                if showingDetails, let item = model.selected {
                    detail(item)
                } else {
                    search
                }
                if showingDetails || model.isError || (model.operation == .loading && !model.filtered.isEmpty) {
                    Divider()
                    footer
                }
            }
        }
        .frame(width: size.width, height: size.height)
        // NSPopover supplies the system backdrop, including its material and arrow.
        .background {
            if reduceTransparency { Color(nsColor: .windowBackgroundColor) }
            else if colorScheme == .light { Color.white.opacity(0.52) }
        }
        .background(panelCommands)
        .onExitCommand(perform: escape)
        .onChange(of: model.operation) { _, operation in
            if operation == nil && !showingDetails { focusSearch() }
        }
        .onChange(of: size) { _, size in onResize(size) }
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
            if model.account != nil && !blocking {
                Button("Focus search") { focusAndSelectSearch() }.keyboardShortcut("f")
                Button("Refresh logins") { model.refresh() }.keyboardShortcut("r").disabled(model.operation != nil)
                if !showingDetails, let current = active {
                    Button("Login details", action: showCurrentDetails).keyboardShortcut("k")
                    Button("Lock QuickVault") { model.lock() }.keyboardShortcut("l")
                    ForEach(model.fields(for: current), id: \.self) { field in
                        Button("Copy \(field.rawValue)") { copyActive(field) }.copyShortcut(field)
                    }
                }
            }
        }
        .frame(width: 0, height: 0).clipped().accessibilityHidden(true)
    }

    private func escape() {
        if model.operation?.isCopying == true { model.cancelCopy() }
        else if model.showsUnlockPanel && model.operation != nil { model.lock() }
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

    private var menu: some View {
        Menu {
            if let current = model.account {
                if model.accounts.count > 1 {
                    Text(current.label)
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
            Divider()
            Button("Quit QuickVault") { model.lock(); NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 16))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .foregroundStyle(.secondary)
        .accessibilityLabel("QuickVault menu")
    }

    private var unlockSubtitle: String {
        if !model.installed { return "Connect a password manager" }
        switch model.operation {
        case .authenticating: return "Confirm on your Mac"
        case .connecting, .loading: return "Opening vault…"
        default: return model.status ?? "Touch ID or Mac password"
        }
    }

    private var welcome: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                UnlockIcon(icon: model.artwork.appIcon, active: model.operation != nil)
                    .frame(width: 50, height: 50)
                VStack(alignment: .leading, spacing: 3) {
                    Text("QuickVault").font(.system(size: 16, weight: .semibold))
                    Text(unlockSubtitle).font(.system(size: 12)).foregroundStyle(.secondary)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: unlockSubtitle)
                }
                Spacer(minLength: 4)
                menu
            }
            .frame(height: 50).padding(.trailing, 4)
            if model.operation != nil {
                Button(action: model.lock) {
                    unlockLabel("Cancel", shortcut: "escape")
                }
                .vaultAction(height: 38)
                .help("Cancel and lock QuickVault (Esc)")
            } else {
                Button {
                    if model.installed { model.unlock() } else { onOpenSettings() }
                } label: {
                    unlockLabel(model.installed ? "Unlock" : "Open Settings",
                                symbol: model.installed ? "touchid" : "gearshape", shortcut: "return")
                }
                .vaultAction(height: 38)
                .keyboardShortcut(.return, modifiers: [])
                .help(model.installed ? "Unlock with Touch ID or your Mac password" : "Open connection settings")
            }
        }.padding(.horizontal, 16)
    }

    private func unlockLabel(_ title: String, symbol: String? = nil, shortcut: String) -> some View {
        HStack(spacing: 7) {
            if let symbol { Image(systemName: symbol).font(.system(size: 16)).accessibilityHidden(true) }
            Text(title).font(.system(size: 14, weight: .medium))
        }
        .frame(maxWidth: .infinity, minHeight: 26)
        .overlay(alignment: .trailing) {
            Image(systemName: shortcut).font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .foregroundStyle(Color(nsColor: .labelColor))
        .contentShape(Capsule())
    }

    private var lockButton: some View {
        Button { model.lock() } label: { Image(systemName: "lock").frame(width: 24, height: 26) }
            .buttonStyle(.plain).keyboardShortcut("l")
            .help("Lock QuickVault (⌘L)").accessibilityLabel("Lock QuickVault")
    }

    private var accountSelection: some View {
        VStack(spacing: 14) {
            HStack {
                Text(model.accounts.isEmpty ? "Connect your account" : "Choose an account").font(.headline)
                Spacer()
                lockButton
                menu
            }
            if model.accounts.isEmpty {
                Text(model.status ?? "Connect your account to continue.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Connection settings…", action: onOpenSettings)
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
                .font(.system(size: 12, weight: .medium)).lineLimit(1)
        }
        .menuStyle(.borderlessButton).frame(width: 110)
        .foregroundStyle(.secondary).disabled(blocking)
        .accessibilityLabel("Filter by project")
    }

    private var search: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").font(.system(size: 14)).foregroundStyle(.secondary)
                    TextField("Search logins", text: $model.query)
                        .tint(.primary)
                        .textFieldStyle(.plain).font(.system(size: 14)).focused($searchFocused)
                        .onSubmit { copyActive(.password) }
                        .onKeyPress(.downArrow) { moveSelection(by: 1) }
                        .onKeyPress(.upArrow) { moveSelection(by: -1) }
                        .onAppear { focusSearch() }
                        .accessibilityLabel("Search logins and projects")
                    if !model.query.isEmpty {
                        Button { model.query = ""; focusSearch() } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }.buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 11).frame(height: 34)
                .controlGlass()
                projectPicker
                menu
                if model.waitingForPassword {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 14))
                            .foregroundStyle(.secondary).frame(width: 22, height: 26)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close QuickVault")
                    .help("Close QuickVault")
                }
            }
            .padding(.leading, 12).padding(.trailing, 16).frame(height: 56)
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

    private var blocking: Bool { model.operation != nil && model.operation?.isCopying != true }

    private var active: VaultItem? { model.selected ?? model.filtered.first }

    private func showCurrentDetails() {
        if let active { showDetails(active) }
    }

    private var results: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(model.filtered) { item in
                        LoginRow(item: item, fields: model.fields(for: item), icon: icons.image(for: item.vaultName),
                                 selected: active == item, showProjectName: model.vaultID == nil,
                                 operation: model.operation, status: model.selected == item && !model.isError ? model.status : nil,
                                 failedField: model.selected == item ? model.failedField : nil,
                                 select: { activate(item) }, copyText: { model.copyDisplayedText(item) },
                                 copy: { model.quickCopy($0, item: item) }, cancel: model.cancelCopy)
                        .contextMenu {
                            if LoginLabel(item).copyableText != nil {
                                Button("Copy displayed text") { model.copyDisplayedText(item) }
                            }
                            ForEach(model.fields(for: item), id: \.self) { field in
                                Button("Copy \(field.rawValue)") { model.quickCopy(field, item: item) }
                            }
                            Divider()
                            Button("Login details") { showDetails(item) }
                            Button("Change project icon…") { icons.choose(for: item.vaultName) }
                        }
                        .disabled(blocking)
                        .id(item.id)
                    }
                }.padding(.horizontal, 8).padding(.bottom, 8)
            }
            .onChange(of: active?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private func activate(_ item: VaultItem) {
        guard !blocking, model.filtered.contains(item) else { return }
        if active == item { showDetails(item); return }
        model.cancelCopy()
        model.dismissMessage()
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
            model.selected = item
        }
    }

    private func showDetails(_ item: VaultItem) {
        guard !blocking, model.filtered.contains(item) else { return }
        if model.selected != item {
            model.cancelCopy()
            model.dismissMessage()
        }
        model.selected = item
        showingDetails = true
    }

    private func detail(_ item: VaultItem) -> some View {
        let label = LoginLabel(item)
        let fields = model.fields(for: item)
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
                if let text = label.copyableText {
                    Button { model.copyDisplayedText(item) } label: {
                        HStack(spacing: 5) {
                            Text(text).lineLimit(1).truncationMode(.middle)
                            Image(systemName: "doc.on.doc").font(.caption)
                        }
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help("Copy displayed text").accessibilityLabel("Copy displayed text \(text)")
                } else if let subtitle = label.subtitle, subtitle != item.domains.first {
                    Text(subtitle).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            .padding(.horizontal, 20)
            .disabled(model.operation != nil)
            Spacer(minLength: 8)
            VStack(spacing: 0) {
                ForEach(fields, id: \.self) { field in
                    Button { model.quickCopy(field, item: item) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: field.symbol).frame(width: 20).foregroundStyle(.secondary)
                            Text("Copy \(field.rawValue)")
                            Spacer()
                            KeyCap(field.shortcut).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 13).frame(height: 43).contentShape(Rectangle())
                    }.buttonStyle(ActionStyle()).copyShortcut(field)
                    if field != fields.last { Divider().padding(.leading, 43) }
                }
            }
            .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)))
            .disabled(blocking)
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
                    Label(status, systemImage: model.failedField == nil ? "checkmark" : "arrow.clockwise")
                } else {
                    Label("Clipboard clears after \(model.clipboardDuration)", systemImage: "clock")
                        .foregroundStyle(.secondary)
                }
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
        guard let active, model.fields(for: active).contains(field) else { return }
        model.quickCopy(field, item: active)
    }

    private func moveSelection(by delta: Int) -> KeyPress.Result {
        // AppKit delivers field-editor arrows during a SwiftUI update.
        DispatchQueue.main.async {
            let items = model.filtered
            guard !items.isEmpty, !blocking else { return }
            model.cancelCopy()
            model.dismissMessage()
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

private extension View {
    @ViewBuilder func copyShortcut(_ field: CredentialField) -> some View {
        switch field {
        case .password: keyboardShortcut(.return, modifiers: [])
        case .username: keyboardShortcut("u")
        case .email: keyboardShortcut("e")
        }
    }
}

extension CredentialField {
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
