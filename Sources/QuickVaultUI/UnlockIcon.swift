import SwiftUI

/// Keep the silver icon still. Only its front card animates while waiting for the Mac or provider.
struct UnlockIcon: View {
    let icon: NSImage?
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let icon {
                Image(nsImage: icon).resizable()
            } else {
                Image(systemName: "lock.rectangle.stack").resizable().scaledToFit().padding(6)
            }
            if active && !reduceMotion, icon != nil {
                OpeningCard()
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct OpeningCard: View {
    @State private var start = Date()

    var body: some View {
        // The timeline exists only while the panel is busy. Changing from Mac
        // authentication to provider loading keeps the same phase.
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { clock in
            Canvas { context, size in
                let elapsed = max(0, clock.date.timeIntervalSince(start))
                // Coordinates on the 50-point QuickVault icon.
                context.scaleBy(x: size.width / 50, y: size.height / 50)
                let face = CGRect(x: 15.1, y: 18.5, width: 23.3, height: 18.9)
                let card = Path(roundedRect: face, cornerRadius: 4.2)
                let intro = min(1, elapsed / 0.32)
                let spread = 1 - pow(1 - intro, 3)
                context.opacity = min(1, elapsed / 0.13)
                context.clip(to: card)
                context.fill(card, with: .color(Color(white: 0.15)))

                // A narrow silver reflection passes over the face as the dots lift.
                let x = -2 + 60 * (elapsed / 1.6).truncatingRemainder(dividingBy: 1)
                context.fill(card, with: .linearGradient(
                    Gradient(colors: [.clear, .white.opacity(0.21), .clear]),
                    startPoint: CGPoint(x: x - 10, y: 24), endPoint: CGPoint(x: x + 10, y: 32)))
                for i in 0..<3 {
                    let time = max(0, elapsed - 0.14 - Double(i) * 0.12)
                    let phase = min(1, time.truncatingRemainder(dividingBy: 1.6) / 0.76)
                    let lift = pow(sin(.pi * phase), 2)
                    let radius = 3.35 - 1.76 * spread + 0.55 * lift
                    let center = CGPoint(x: face.midX + Double(i - 1) * 6.1 * spread,
                                         y: face.midY - 2.5 * (1 - spread) - 2.8 * lift)
                    let dot = CGRect(x: center.x - radius, y: center.y - radius,
                                     width: 2 * radius, height: 2 * radius)
                    context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.72 + 0.28 * lift)))
                }
            }
        }
    }
}
