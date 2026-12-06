import SwiftUI
import AppKit
import ServiceManagement
import VaultPanelCore

private let accent = Color(red: 0.16, green: 0.55, blue: 0.56)

public struct VaultPanelView: View {
    @ObservedObject var model: VaultModel
    @FocusState private var searchFocused: Bool
    @State private var arrowIndex: Int? = nil
    @State private var startAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemMessage: String?
    private let assets: URL?

    public init(model: VaultModel, assets: URL? = Bundle.main.resourceURL?.appendingPathComponent("Providers")) {
        self.model = model; self.assets = assets
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.registry.providers.count > 1 {
                providerSwitcher
                Divider()
            }
            if !model.installed { setup }
            else if !model.unlocked { locked }
            else if let selected = model.selected { detail(selected) }
            else if model.account == nil { accountSelection }
            else { search }
            Divider()
            footer
        }
        .frame(width: 375, height: 560)
        .background(.background)
        .tint(accent)
        .onChange(of: model.unlocked) { _, state in if state { searchFocused = true } }
        .onChange(of: model.selected) { _, item in if item == nil { searchFocused = model.unlocked } }
        .onChange(of: model.filtered) { _, _ in arrowIndex = nil }
        .onAppear { searchFocused = model.unlocked && model.selected == nil }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Group {
                if let path = assets?.deletingLastPathComponent().appendingPathComponent("VaultPanel.png"),
                   let icon = NSImage(contentsOf: path) {
                    Image(nsImage: icon).resizable().scaledToFit()
                } else {
                    Image(systemName: "rectangle.inset.filled.and.person.filled")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .background(accent, in: RoundedRectangle(cornerRadius: 10))
                }
            }.frame(width: 37, height: 37).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("VaultPanel").font(.headline)
                Text("Your passwords, your provider").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if model.unlocked {
                Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).disabled(model.operation != nil).help("Refresh items").accessibilityLabel("Refresh items")
                Button { model.lock() } label: { Image(systemName: "lock") }
                    .buttonStyle(.borderless).help("Lock VaultPanel").accessibilityLabel("Lock VaultPanel")
            }
            Menu {
                Button("Open provider app") {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: model.provider.descriptor.appBundleID) {
                        NSWorkspace.shared.open(url)
                    } else { NSWorkspace.shared.open(model.provider.descriptor.setupURL) }
                }
                Button { toggleLaunchAtLogin() } label: {
                    if startAtLogin { Label("Launch at login", systemImage: "checkmark") }
                    else { Text("Launch at login") }
                }
                Divider()
                Button("Quit VaultPanel") { model.lock(); NSApplication.shared.terminate(nil) }
            } label: { Image(systemName: "ellipsis.circle").font(.system(size: 17)) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("VaultPanel settings")
        }.padding(15)
    }

    private func logo(size: CGFloat = 32, descriptor: ProviderDescriptor? = nil) -> some View {
        Group {
            if let path = assets?.appendingPathComponent((descriptor ?? model.provider.descriptor).logoResource + ".png"),
               let image = NSImage(contentsOf: path) {
                Image(nsImage: image).resizable().scaledToFit()
            } else { Image(systemName: "lock.shield").resizable().scaledToFit().padding(7) }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }

    private var providerSwitcher: some View {
        HStack(spacing: 7) {
            ForEach(model.registry.providers, id: \.descriptor.id) { provider in
                let chosen = model.providerID == provider.descriptor.id
                Button { model.switchProvider(provider.descriptor.id) } label: {
                    HStack(spacing: 6) {
                        logo(size: 20, descriptor: provider.descriptor)
                        Text(provider.descriptor.name)
                            .font(.system(size: 12, weight: chosen ? .semibold : .regular))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if chosen {
                            Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(accent)
                        } else if !provider.isInstalled {
                            Image(systemName: "arrow.down.circle").font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding(.horizontal, 9).padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(chosen ? accent.opacity(0.15) : Color.secondary.opacity(0.07),
                                    in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(chosen ? accent.opacity(0.55) : .clear))
                }.buttonStyle(.plain)
                    .disabled(model.operation != nil)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                    .help(provider.isInstalled ? "Switch to " + provider.descriptor.name : "Set up " + provider.descriptor.name)
            }
        }.padding(.horizontal, 13).padding(.vertical, 9)
    }

    private var providerCard: some View {
        HStack(spacing: 10) {
            logo()
            VStack(alignment: .leading, spacing: 2) {
                Text(model.provider.descriptor.name).font(.subheadline.weight(.semibold))
                Text(model.installed ? "Official CLI integration" : "Setup required")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if model.installed { Image(systemName: "checkmark.circle.fill").foregroundStyle(accent) }
        }.padding(12).background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
    }

    private var setup: some View {
        VStack(spacing: 16) {
            Spacer()
            logo(size: 72)
            Text("Connect your password manager").font(.title3.weight(.semibold))
            Text(model.provider.descriptor.setupInstructions)
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button { NSWorkspace.shared.open(model.provider.descriptor.setupURL) } label: {
                Label("Official setup guide", systemImage: "arrow.up.right").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).controlSize(.large)
            Button("Check again") { model.checkInstallation() }.buttonStyle(.borderless)
            Spacer()
            Text("VaultPanel never asks for your provider password or authentication tokens.").font(.caption)
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.padding(24).frame(maxWidth: .infinity)
    }

    private var locked: some View {
        VStack(spacing: 15) {
            Spacer()
            Image(systemName: "lock.shield").font(.system(size: 45, weight: .light)).foregroundStyle(accent)
            Text("Unlock your vault access").font(.title3.bold())
            Text("Use Touch ID or your Mac password. Your provider handles its own authentication.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            providerCard
            Button { model.unlock() } label: {
                HStack {
                    if model.operation != nil { ProgressView().controlSize(.small) }
                    else { Image(systemName: "lock.open") }
                    Text(model.operation == nil ? "Unlock VaultPanel" : "Authenticating…").fontWeight(.semibold)
                }.frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).controlSize(.large).disabled(model.operation != nil)
            Spacer()
        }.padding(24).frame(maxWidth: .infinity)
    }

    private var accountSelection: some View {
        VStack(alignment: .leading, spacing: 14) {
            providerCard
            Text("Choose an account").font(.headline)
            if let operation = model.operation {
                HStack { ProgressView().controlSize(.small); Text(operation.message).font(.subheadline) }
                Spacer()
            } else if model.accounts.isEmpty {
                Text("Follow your provider’s CLI setup instructions, then refresh.")
                    .foregroundStyle(.secondary).font(.subheadline)
                Button("Setup instructions") { NSWorkspace.shared.open(model.provider.descriptor.setupURL) }
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(model.accounts) { account in
                            Button { model.chooseAccount(account) } label: {
                                HStack {
                                    Image(systemName: "person.crop.circle").font(.system(size: 19))
                                    Text(account.label).font(.subheadline).lineLimit(2)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption)
                                }.padding(12).contentShape(Rectangle())
                            }.buttonStyle(.plain).background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 9))
                        }
                    }
                }
            }
        }.padding(15)
    }

    private var search: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                logo(size: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.provider.descriptor.name).font(.caption.weight(.semibold))
                    Text(model.account?.label ?? "").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if model.accounts.count > 1 {
                    Menu {
                        ForEach(model.accounts) { account in
                            Button { model.chooseAccount(account) } label: {
                                if account == model.account { Label(account.label, systemImage: "checkmark") }
                                else { Text(account.label) }
                            }.disabled(model.operation != nil)
                        }
                    } label: { Image(systemName: "arrow.left.arrow.right").font(.caption) }
                        .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Switch account")
                }
                Spacer(minLength: 0)
            }.padding(.horizontal, 15).padding(.top, 12)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(model.provider.descriptor.supportsDomainSearch ? "Search logins, domains, vaults…" : "Search logins, vaults…", text: $model.query)
                    .textFieldStyle(.plain).focused($searchFocused)
                    .onSubmit { selectResult() }
                    .onKeyPress(.downArrow) { moveSelection(by: 1); return .handled }
                    .onKeyPress(.upArrow) { moveSelection(by: -1); return .handled }
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }.padding(11).background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 12).padding(.top, 10)
            HStack(spacing: 9) {
                Menu {
                    Button("All vaults") { model.vaultID = nil }
                    ForEach(model.vaults, id: \.id) { vault in Button(vault.name) { model.vaultID = vault.id } }
                } label: {
                    Label(model.vaults.first(where: { $0.id == model.vaultID })?.name ?? "All vaults", systemImage: "square.stack")
                        .font(.caption.weight(.medium))
                }.menuStyle(.borderlessButton).fixedSize()
                Button { model.favoritesOnly.toggle() } label: {
                    Image(systemName: model.favoritesOnly ? "star.fill" : "star").foregroundStyle(model.favoritesOnly ? .yellow : .secondary)
                }.buttonStyle(.plain).help("Favorites only").accessibilityLabel("Favorites only")
                Spacer()
                Text("\(model.filtered.count) items").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 13).padding(.vertical, 12)
            Divider()
            if model.filtered.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    if model.operation != nil { ProgressView().controlSize(.small) }
                    else { Image(systemName: "magnifyingglass").font(.system(size: 30)).foregroundStyle(.secondary) }
                    Text(model.operation?.message ?? "No matching logins").font(.subheadline.weight(.medium))
                    if model.operation == nil { Text("Try a different search or vault.").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                }.frame(maxWidth: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(model.filtered.enumerated()), id: \.element.id) { index, item in
                                Button { model.selected = item } label: {
                                    itemRow(item, active: arrowIndex == index)
                                }.buttonStyle(.plain).id(item.id)
                            }
                        }.padding(6)
                    }.onChange(of: arrowIndex) { _, index in
                        if let index, model.filtered.indices.contains(index) { proxy.scrollTo(model.filtered[index].id, anchor: .center) }
                    }
                }
            }
        }
    }

    private func itemRow(_ item: VaultItem, active: Bool) -> some View {
        HStack(spacing: 10) {
            Text(String(item.title.prefix(1)).uppercased()).font(.system(size: 15, weight: .semibold))
                .frame(width: 36, height: 36).foregroundStyle(accent)
                .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(item.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    if item.favorite { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(.yellow) }
                }
                Text(([item.vaultName] + item.domains.prefix(1)).joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
        }.padding(8).contentShape(Rectangle())
            .background(active ? accent.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 9))
    }

    private func detail(_ item: VaultItem) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Button { model.selected = nil } label: { Label("Back to search", systemImage: "chevron.left").font(.subheadline) }
                .buttonStyle(.borderless).disabled(model.operation != nil)
            HStack(spacing: 12) {
                Text(String(item.title.prefix(1)).uppercased()).font(.system(size: 23, weight: .semibold))
                    .frame(width: 47, height: 47).foregroundStyle(accent)
                    .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title).font(.title3.bold()).lineLimit(2)
                    Text(item.vaultName + (item.domains.first.map { " · " + $0 } ?? ""))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
            }.padding(.vertical, 9)
            ForEach(CredentialField.allCases.filter { item.fields.contains($0) }, id: \.self) { field in
                Button { model.copy(field, item: item) } label: {
                    HStack {
                        Image(systemName: field == .password ? "key" : (field == .email ? "envelope" : "person")).frame(width: 20)
                        Text("Copy \(field.rawValue)").fontWeight(.medium)
                        Spacer()
                        if field == .password { Text("••••••••").font(.system(.callout, design: .monospaced)).opacity(0.65) }
                        Image(systemName: "doc.on.doc")
                    }.padding(13).frame(maxWidth: .infinity)
                        .background(field == .password ? accent.opacity(0.19) : .secondary.opacity(0.11),
                                    in: RoundedRectangle(cornerRadius: 11))
                }.buttonStyle(.plain).disabled(model.operation != nil)
            }
            Text("Values are requested only when you choose to copy. The clipboard is cleared after 30 seconds if unchanged.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }.padding(16).frame(maxHeight: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 7) {
            if model.operation != nil { ProgressView().controlSize(.small) }
            else { Image(systemName: model.isError ? "exclamationmark.circle" : "lock.shield")
                .foregroundStyle(model.isError ? Color.orange : accent) }
            Text(model.operation?.message ?? model.status ?? loginItemMessage ??
                 (model.unlocked ? "Local session · locks after 5 min" : "No passwords stored by VaultPanel"))
                .font(.caption).foregroundStyle(.secondary).lineLimit(3)
            Spacer(minLength: 0)
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func selectResult() {
        let entries = model.filtered
        guard !entries.isEmpty else { return }
        let index = min(arrowIndex ?? 0, entries.count - 1)
        model.selected = entries[index]
    }
    private func moveSelection(by delta: Int) {
        guard !model.filtered.isEmpty else { return }
        let current = arrowIndex ?? (delta > 0 ? -1 : model.filtered.count)
        arrowIndex = max(0, min(current + delta, model.filtered.count - 1))
    }
    private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
            startAtLogin = SMAppService.mainApp.status == .enabled
            loginItemMessage = SMAppService.mainApp.status == .requiresApproval ? "Approve in System Settings → Login Items." :
                (startAtLogin ? "Launch at login enabled." : "Launch at login disabled.")
        } catch { loginItemMessage = "Couldn't update login items." }
    }
}
