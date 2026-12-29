import AppKit
import SwiftUI
import QuickVaultCore

extension View {
    func controlGlass(interactive: Bool = false) -> some View {
        background {
            Capsule(style: .circular).fill(.primary.opacity(0.055))
                .capsuleMaterial(interactive: interactive)
                .overlay(Capsule(style: .circular).strokeBorder(.primary.opacity(0.09)))
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func capsuleMaterial(interactive: Bool) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            glassEffect(interactive ? .regular.interactive() : .regular, in: Capsule(style: .circular))
        } else {
            background(.thinMaterial, in: Capsule())
        }
        #else
        background(.thinMaterial, in: Capsule())
        #endif
    }
}

struct LoginRow: View {
    let item: VaultItem
    let icon: NSImage?
    let selected: Bool
    let showProjectName: Bool
    let operation: VaultModel.Operation?
    let status: String?
    let select: () -> Void
    let copyText: () -> Void
    let copy: (CredentialField) -> Void
    let cancel: () -> Void

    @State private var hovering = false
    @State private var hoveringText = false

    var body: some View {
        let label = LoginLabel(item)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 0) {
            header(label)
            if selected {
                HStack(spacing: 7) {
                    if item.fields.contains(.username) { action(.username) }
                    if item.fields.contains(.password) { action(.password) }
                    if item.fields.contains(.email) { action(.email) }
                }
                .padding(.horizontal, 9).padding(.bottom, 10).padding(.top, 2)
            }
        }
        .background(.primary.opacity(selected ? 0.07 : 0), in: shape)
        .overlay(shape.strokeBorder(.primary.opacity(selected ? 0.09 : 0)).allowsHitTesting(false))
        .contentShape(shape)
        .onHover { hovering = $0 }
    }

    private func header(_ label: LoginLabel) -> some View {
        ZStack {
            // One continuous hit area under the content. The only separate target is
            // the displayed account label, whose width follows the actual text.
            Button(action: select) {
                Color.clear.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(selected ? "Login details (⌘K)" : "Show copy actions")
            .accessibilityLabel("\(item.title), \(item.vaultName)")
            .accessibilityHint(selected ? "Open login details" : "Show copy actions")
            .accessibilityAddTraits(selected ? .isSelected : [])

            HStack(spacing: 10) {
                ProjectAvatar(name: item.vaultName, image: icon, size: 32)
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Text(label.service).font(.system(size: 13.5, weight: .medium))
                        if item.favorite {
                            Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                    }
                    .allowsHitTesting(false).accessibilityHidden(true)
                    if let text = label.copyableText {
                        Button(action: copyText) {
                            displayedText(text).frame(height: 20).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { hoveringText = $0 }
                        .help("Copy displayed text instantly · \(text)")
                        .accessibilityLabel("Copy displayed text \(text)")
                    } else if let subtitle = label.subtitle {
                        Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
                            .frame(height: 20).allowsHitTesting(false)
                    }
                }
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                if showProjectName {
                    Text(item.vaultName).font(.system(size: 11.5))
                        .foregroundStyle(.secondary).frame(maxWidth: 90, alignment: .trailing)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                Image(systemName: selected ? "info.circle" : "chevron.down")
                    .font(.system(size: selected ? 14 : 10, weight: .medium))
                    .foregroundStyle(hovering ? .primary : .secondary)
                    .opacity(selected || hovering ? 1 : 0.45).frame(width: 15)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            .padding(.horizontal, 11)
            .lineLimit(1)
        }
        .frame(height: 54)
    }

    private func displayedText(_ text: String) -> some View {
        HStack(spacing: 5) {
            Text(text).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                .underline(hoveringText)
            if selected && status == "Text copied" {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .medium))
            } else if selected || hovering {
                Image(systemName: "doc.on.doc").font(.system(size: 10))
            }
        }
        .foregroundStyle(hoveringText ? .primary : .secondary)
    }

    private func action(_ field: CredentialField) -> some View {
        let waiting = operation == .copying(field)
        let done = status == "\(field.title) copied"
        let compact = field == .email && item.fields.count > 1
        let title = "Copy \(field.rawValue)"
        return Button {
            if waiting { cancel() } else { copy(field) }
        } label: {
            HStack(spacing: 6) {
                if waiting {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: done ? "checkmark" : field.symbol)
                        .font(.system(size: 12, weight: .medium))
                }
                if !compact {
                    Text(waiting ? "Copying…" : done ? "Copied" : title).font(.system(size: 12, weight: .medium))
                    if waiting {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    } else if !done {
                        Text(field.shortcut).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }
            .lineLimit(1)
            .frame(minWidth: compact ? 36 : 0, maxWidth: compact ? 36 : .infinity, minHeight: 32)
            .contentShape(Capsule())
        }
        .buttonStyle(CopyButtonStyle())
        .help(waiting ? "Cancel (Esc)" : title + " (" + field.shortcut + ")")
        .accessibilityLabel(waiting ? "Cancel copying \(field.rawValue)" : title)
    }
}

private struct CopyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.primary.opacity(configuration.isPressed ? 0.11 : 0), in: Capsule())
            .controlGlass(interactive: true)
    }
}
