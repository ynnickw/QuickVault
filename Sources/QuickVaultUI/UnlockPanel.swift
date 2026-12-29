import SwiftUI

/// One action before authentication. While busy, the entire panel becomes a status display.
struct UnlockPanel<MenuContent: View>: View {
    @ObservedObject var model: VaultModel
    let openSettings: () -> Void
    let menu: MenuContent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var confirming: Bool { model.operation == .authenticating }
    private var busy: Bool { model.operation != nil }
    private var message: String? {
        if !model.installed { return "Connect a password manager" }
        return model.status
    }

    // Give the outgoing label time to clear the incoming label's position.
    // This only times the artwork. Actions and authentication remain immediate.
    private var stageTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 6))
                .animation(.easeOut(duration: 0.16).delay(0.09)),
            removal: .opacity.combined(with: .scale(scale: 0.96))
                .animation(.easeIn(duration: 0.09)))
    }

    var body: some View {
        ZStack {
            if busy {
                UnlockProgress(confirming: confirming)
                    .transition(stageTransition)
            } else {
                prompt.transition(stageTransition)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: busy)
        .overlay(alignment: .topTrailing) {
            Group {
                if busy {
                    Button(action: model.lock) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16)).foregroundStyle(.secondary)
                            .frame(width: 30, height: 30).contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel unlock")
                    .help("Cancel and lock QuickVault (Esc)")
                } else {
                    menu
                }
            }
            .frame(width: 30, height: 30).padding(8)
        }
    }

    private var prompt: some View {
        VStack(spacing: 0) {
            Group {
                if let message {
                    Text(message).multilineTextAlignment(.center)
                        .font(.system(size: 14, weight: .medium))
                        .padding(.horizontal, 30)
                } else {
                    VaultMark()
                        .fill(.primary, style: FillStyle(eoFill: true))
                        .frame(width: 38, height: 34)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Button {
                if model.installed { model.unlock() } else { openSettings() }
            } label: {
                Label(model.installed ? "Unlock QuickVault" : "Open Settings",
                      systemImage: model.installed ? "touchid" : "gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: 26)
                    .overlay(alignment: .trailing) {
                        Image(systemName: "return").font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    .foregroundStyle(Color(nsColor: .labelColor))
                    .contentShape(Capsule())
            }
            .vaultAction(height: 38)
            .keyboardShortcut(.return, modifiers: [])
            .help(model.installed ? "Unlock with Touch ID or your Mac password" : "Open connection settings")
        }
        .padding(.horizontal, 16).padding(.bottom, 16)
    }
}

private struct UnlockProgress: View {
    let confirming: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var start = Date()

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: confirming ? "touchid" : "lock.open.fill")
                .font(.system(size: confirming ? 38 : 30, weight: .regular))
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .frame(width: 56, height: 56)
            ZStack {
                Text(confirming ? "Confirm on your Mac" : "Opening vault…")
                    .font(.system(size: 15, weight: .medium))
                    .frame(height: 26)
                    .id(confirming)
                    .transition(reduceMotion ? .identity : .push(from: .bottom))
            }
            .frame(height: 26)
            .animation(reduceMotion ? nil : .smooth(duration: 0.21), value: confirming)
            .frame(height: 38)
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 60)) { clock in
                    PasswordWave(elapsed: clock.date.timeIntervalSince(start),
                                 opening: confirming ? 0 : 1, glow: !reduceTransparency)
                        .animation(.smooth(duration: 0.38), value: confirming)
                }
                .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Pulse outward while the Mac is waiting, then sweep across as logins arrive.
/// This is indeterminate and never holds the list back to finish a cycle.
private struct PasswordWave: View, Animatable {
    let elapsed: TimeInterval
    var opening: Double
    let glow: Bool
    var animatableData: Double {
        get { opening }
        set { opening = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2 - 15)
            let phase = max(0, elapsed) * 2 * .pi / 1.65
            if glow {
                let origin = CGPoint(x: center.x + opening * sin(phase) * 80, y: center.y)
                let light = 0.09 + 0.035 * cos(phase)
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                    Gradient(colors: [Color.primary.opacity(light), .clear]), center: origin,
                    startRadius: 0, endRadius: 116))
            }

            for side in [-1.0, 1.0] {
                for index in 0..<7 {
                    let n = Double(index)
                    let distance = 39 + 15 * n
                    let angle = phase - side * distance / 15 * 0.71
                    let pulse = cos(phase - n * 0.71)
                    let wave = 0.5 + 0.5 * (pulse + (cos(angle) - pulse) * opening)
                    let strength = 1 - n / 8
                    let radius = (2.3 + 1.8 * wave) * sqrt(strength)
                    let x = center.x + side * distance
                    let y = center.y + 8 * sin(angle) * strength * opening
                    let box = CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)
                    context.fill(Path(ellipseIn: box), with: .color(.primary.opacity((0.24 + 0.74 * wave) * strength)))
                }
            }
        }
    }
}
