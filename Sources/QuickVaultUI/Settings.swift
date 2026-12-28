import SwiftUI
import AppKit
import ServiceManagement
import QuickVaultCore

/// A separate native window. The quick-access popover never changes providers.
public struct QuickVaultSettingsView: View {
    @ObservedObject var model: VaultModel
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemMessage: String?
    public init(model: VaultModel) {
        self.model = model
    }

    public var body: some View {
        Form {
            Section {
                Picker("Password manager", selection: Binding(
                    get: { model.providerID },
                    set: { model.switchProvider($0) }
                )) {
                    ForEach(model.registry.providers, id: \.descriptor.id) { provider in
                        Text(provider.descriptor.name).tag(provider.descriptor.id)
                    }
                }
                .disabled(model.operation != nil)
                HStack {
                    Text(model.installed ? "CLI installed" : "Setup required")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Setup guide") { NSWorkspace.shared.open(model.provider.descriptor.setupURL) }
                    Button("Check") { model.checkInstallation() }
                }
            } footer: {
                Text("Switching providers locks QuickVault.")
            }
            Section {
                Toggle("Open at login", isOn: Binding(get: { launchAtLogin }, set: { changeLoginItem($0) }))
                    .toggleStyle(.switch)
                if let message = loginItemMessage {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 380, height: 230)
        .tint(.primary)
        .onAppear {
            model.checkInstallation()
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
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
