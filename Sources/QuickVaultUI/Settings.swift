import SwiftUI
import AppKit
import ServiceManagement
import QuickVaultCore

/// A separate native window. The quick-access popover never changes providers.
public struct QuickVaultSettingsView: View {
    @ObservedObject var model: VaultModel
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemMessage: String?
    private let assets: URL?

    public init(model: VaultModel, assets: URL? = Bundle.main.resourceURL?.appendingPathComponent("Providers")) {
        self.model = model
        self.assets = assets
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Password provider").font(.title2.weight(.semibold))
                Text("Choose the manager QuickVault uses when you open its menu-bar panel.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 7) {
                ForEach(model.registry.providers, id: \.descriptor.id) { provider in
                    providerRow(provider)
                }
            }
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.installed ? "Official CLI installed" : "Setup required")
                        .font(.subheadline.weight(.medium))
                    Text(model.installed ? "Authentication stays with your provider." : "Install and authenticate its official CLI.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Setup guide") { NSWorkspace.shared.open(model.provider.descriptor.setupURL) }
                Button("Check") { model.checkInstallation() }.help("Check CLI installation")
            }
            Divider()
            Toggle("Launch QuickVault at login", isOn: Binding(get: { launchAtLogin }, set: { changeLoginItem($0) }))
                .toggleStyle(.switch)
            if let message = loginItemMessage {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text("Changing providers clears the current local session. Unlock again in the menu bar to access the newly selected provider.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(width: 440, height: 380)
        .background(.background)
        .tint(quickVaultAccent)
        .onAppear {
            model.checkInstallation()
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func providerRow(_ provider: any PasswordProvider) -> some View {
        let chosen = provider.descriptor.id == model.providerID
        return Button { model.switchProvider(provider.descriptor.id) } label: {
            HStack(spacing: 11) {
                Image(systemName: chosen ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(chosen ? quickVaultAccent : .secondary)
                    .font(.system(size: 16))
                    .accessibilityHidden(true)
                Group {
                    if let path = assets?.appendingPathComponent(provider.descriptor.logoResource + ".png"),
                       let image = NSImage(contentsOf: path) {
                        Image(nsImage: image).resizable().scaledToFit()
                    } else {
                        Image(systemName: "lock.shield").resizable().scaledToFit().padding(5)
                    }
                }.frame(width: 33, height: 33).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(provider.descriptor.name).font(.subheadline.weight(.semibold))
                    Text(provider.isInstalled ? "CLI available" : "Setup required")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if chosen { Text("Selected").font(.caption2.weight(.medium)).foregroundStyle(quickVaultAccent) }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(chosen ? quickVaultAccent.opacity(0.10) : Color.secondary.opacity(0.07),
                        in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(chosen ? quickVaultAccent.opacity(0.5) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.operation != nil)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityLabel(provider.descriptor.name + (chosen ? ", selected" : ""))
    }

    private func changeLoginItem(_ enabled: Bool) {
        do {
            if enabled && SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            else if !enabled && SMAppService.mainApp.status != .notRegistered { try SMAppService.mainApp.unregister() }
            launchAtLogin = SMAppService.mainApp.status == .enabled
            loginItemMessage = SMAppService.mainApp.status == .requiresApproval
                ? "Approve QuickVault in System Settings → Login Items." : nil
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            loginItemMessage = "Could not update the login item. Check System Settings."
        }
    }
}
