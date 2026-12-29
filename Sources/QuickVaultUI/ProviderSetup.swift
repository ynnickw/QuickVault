import AppKit
import SwiftUI
import QuickVaultCore

/// CLI presence is a local file check. Only Connect can start authentication.
struct ProviderSetup: View {
    @ObservedObject var model: VaultModel
    let openVault: () -> Void
    @State private var installed: Set<String>
    @State private var connecting = false
    @State private var checked = false

    @MainActor init(model: VaultModel, openVault: @escaping () -> Void) {
        self.model = model
        self.openVault = openVault
        _installed = State(initialValue: model.registry.installedIDs)
    }

    private var provider: ProviderDescriptor { model.provider.descriptor }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Password manager").font(.headline)
                Spacer()
                Link("Setup guide ↗", destination: provider.setupURL)
                    .font(.callout).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 206), spacing: 10)], spacing: 8) {
                ForEach(model.registry.descriptors) { choice($0) }
            }
            .disabled(connecting || model.operation != nil)
            if model.unlocked {
                Text("Switching password managers locks QuickVault.").font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 13) {
                step(1, model.installed ? "Command-line tool installed" : "Install the command-line tool",
                     done: model.installed) {
                    if !model.installed {
                        if let command = provider.installCommand {
                            CommandRow(command: command)
                        } else {
                            Link("Open installation instructions ↗", destination: provider.setupURL)
                        }
                    }
                }
                Divider()
                step(2, model.connectionReady ? "Signed in" : "Sign in to \(provider.name)", done: model.connectionReady) {
                    if !model.connectionReady {
                        Text(provider.setupInstructions).font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let command = provider.signInCommand {
                            CommandRow(command: command)
                        } else if let id = provider.appBundleID,
                                  let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                            Button("Open \(provider.name)") { NSWorkspace.shared.open(app) }.controlSize(.small)
                        }
                    }
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)))
            HStack(spacing: 10) {
                if connecting {
                    UnlockIcon(icon: model.artwork.appIcon, active: true).frame(width: 28, height: 28)
                    Text(model.operation?.message ?? "Connecting…").font(.callout)
                    Spacer()
                    Button("Cancel") { model.lock() }
                } else {
                    Button("Open Terminal") {
                        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
                            NSWorkspace.shared.open(app)
                        }
                    }
                    Spacer()
                    if !model.installed {
                        Button("Check again") { refresh(); checked = true }.keyboardShortcut(.defaultAction)
                    } else {
                        Button(model.connectionReady ? "Open QuickVault" : "Connect") { connecting = true }
                            .keyboardShortcut(.defaultAction)
                            .disabled(model.operation != nil)
                    }
                }
            }
            if !connecting {
                if let message = model.status, model.isError {
                    Label(message, systemImage: "exclamationmark.circle")
                } else if !model.installed {
                    Text(checked ? "Tool not found. Check the installation or open the setup guide." :
                         "Run the commands in Terminal, then return here to connect.")
                } else if model.connectionReady {
                    Label("Connected for this session", systemImage: "checkmark.circle")
                } else {
                    Text("Already signed in? Choose Connect to unlock using your Mac.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .font(.callout)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { event in
            if (event.object as? NSWindow)?.delegate is SettingsWindowController { refresh() }
        }
        .task(id: connecting) {
            guard connecting else { return }
            let opened = await model.connectFromSettings()
            guard !Task.isCancelled else { return }
            connecting = false
            if opened { openVault() }
        }
        .onDisappear {
            if connecting {
                connecting = false
                model.lock()
            }
        }
    }

    private func refresh() {
        installed = model.registry.installedIDs
        model.checkInstallation()
    }

    private func choice(_ candidate: ProviderDescriptor) -> some View {
        let selected = candidate.id == model.providerID
        let status = selected && model.connectionReady ? "Connected" :
            (installed.contains(candidate.id) ? "CLI installed" : "Setup required")
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            model.switchProvider(candidate.id)
            checked = false
            refresh()
        } label: {
            HStack(spacing: 10) {
                model.artwork.logo(for: candidate, size: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.name).font(.system(size: 13, weight: .medium))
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
        .buttonStyle(.plain).help(candidate.name + " · " + status)
        .accessibilityLabel(candidate.name).accessibilityValue(status)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func step<Body: View>(_ number: Int, _ title: String, done: Bool,
                                  @ViewBuilder details: () -> Body) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle").font(.system(size: 16))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.system(size: 13, weight: .medium))
                details()
            }
        }
    }
}

private struct CommandRow: View {
    let command: String
    @State private var copied = false

    var body: some View {
        HStack(spacing: 8) {
            Text(command).font(.system(size: 11.5, design: .monospaced)).textSelection(.enabled)
            Spacer(minLength: 0)
            Button {
                NSPasteboard.general.clearContents()
                copied = NSPasteboard.general.setString(command, forType: .string)
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc").frame(width: 24, height: 26)
            }
            .buttonStyle(.plain).help("Copy command").accessibilityLabel("Copy \(command)")
            .task(id: copied) {
                guard copied else { return }
                do { try await Task.sleep(for: .seconds(1.4)) } catch { return }
                copied = false
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 3)
        .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 7))
        .onChange(of: command) { _, _ in copied = false }
    }
}
