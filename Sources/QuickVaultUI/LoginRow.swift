import AppKit
import SwiftUI
import QuickVaultCore

extension View {
    func controlGlass() -> some View {
        background {
            Capsule(style: .circular).fill(.primary.opacity(0.055))
                .capsuleMaterial()
                .overlay(Capsule(style: .circular).strokeBorder(.primary.opacity(0.09)))
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func capsuleMaterial() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: Capsule(style: .circular))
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
    let fields: [CredentialField]
    let icon: NSImage?
    let selected: Bool
    let showProjectName: Bool
    let operation: VaultModel.Operation?
    let status: String?
    let failedField: CredentialField?
    let select: () -> Void
    let copyText: () -> Void
    let copy: (CredentialField) -> Void
    let cancel: () -> Void

    @State private var hovering = false
    @State private var hoveringText = false
    @State private var hoveredAction: CredentialField?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let label = LoginLabel(item)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 0) {
            header(label)
            if selected {
                HStack(spacing: 7) {
                    if fields.contains(.username) { action(.username) }
                    if fields.contains(.email) && !fields.contains(.username) { action(.email) }
                    if fields.contains(.password) { action(.password) }
                    if fields.contains(.email) && fields.contains(.username) { action(.email) }
                    if fields.isEmpty {
                        Text("No saved login fields").font(.callout).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 32)
                    }
                }
                .padding(.horizontal, 9).padding(.bottom, 10).padding(.top, 2)
            }
        }
        .background {
            if selected {
                shape.fill(.primary.opacity(hovering ? 0.085 : 0.055))
            } else if hovering {
                hoverSurface(shape).allowsHitTesting(false).transition(.opacity)
            }
        }
        .contentShape(shape)
        .onHover { entered in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { hovering = entered }
        }
    }

    @ViewBuilder private func hoverSurface(_ shape: RoundedRectangle) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !reduceTransparency {
            Color.clear.glassEffect(.regular, in: shape)
        } else {
            shape.fill(.primary.opacity(0.08))
        }
        #else
        shape.fill(.primary.opacity(0.08))
        #endif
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
        let failure = failedField == field ? status : nil
        let compact = field == .email && fields.count == 3
        let title = "Copy \(field.rawValue)"
        return Button {
            if waiting { cancel() } else { copy(field) }
        } label: {
            HStack(spacing: 6) {
                if waiting {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: failure != nil ? "arrow.clockwise" : done ? "checkmark" : field.symbol)
                        .font(.system(size: 12, weight: .medium))
                }
                if !compact {
                    Text(failure ?? (waiting ? "Copying…" : done ? "Copied" : title)).font(.system(size: 12, weight: .medium))
                    if waiting {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    } else if !done && failure == nil {
                        Text(field.shortcut).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }
            .lineLimit(1)
            .frame(maxWidth: compact ? 16 : .infinity, minHeight: 22)
            .contentShape(Capsule())
            .foregroundStyle(Color(nsColor: .labelColor))
        }
        .vaultAction(hovered: hoveredAction == field)
        .onHover { entered in
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.16)) {
                if entered { hoveredAction = field }
                else if hoveredAction == field { hoveredAction = nil }
            }
        }
        .help(failure ?? (waiting ? "Cancel (Esc)" : title + " (" + field.shortcut + ")"))
        .accessibilityLabel(waiting ? "Cancel copying \(field.rawValue)" : title)
        .accessibilityValue(failure ?? (done ? "Copied" : ""))
    }
}

extension View {
    // A primary tint becomes a solid white glass fill in a key dark-mode popover.
    // Keep the native controls neutral even when an ancestor supplies a tint.
    func vaultAction(height: CGFloat = 32, hovered: Bool = false) -> some View {
        nativeActionStyle()
            .tint(nil)
            .buttonBorderShape(.capsule)
            .controlSize(.large).frame(height: height)
            .background(.primary.opacity(hovered ? 0.085 : 0.055), in: Capsule())
    }

    @ViewBuilder private func nativeActionStyle() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            buttonStyle(.glass(.regular.interactive()))
        } else {
            buttonStyle(.bordered)
        }
        #else
        buttonStyle(.bordered)
        #endif
    }
}
