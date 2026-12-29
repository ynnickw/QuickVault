import AppKit
import SwiftUI

/// The two cards from the app icon, without its square backing. Both the
/// space between cards and the keyhole let the menu bar show through.
struct VaultMark: Shape {
    func path(in rect: CGRect) -> Path {
        var mark = Path()
        mark.move(to: CGPoint(x: 1.5, y: 12.4))
        mark.addQuadCurve(to: CGPoint(x: 0, y: 10.2), control: CGPoint(x: 0, y: 11.7))
        mark.addLine(to: CGPoint(x: 0, y: 3))
        mark.addQuadCurve(to: CGPoint(x: 3, y: 0), control: .zero)
        mark.addLine(to: CGPoint(x: 12.4, y: 0))
        mark.addQuadCurve(to: CGPoint(x: 14.7, y: 2.25), control: CGPoint(x: 14.6, y: 0))
        mark.addLine(to: CGPoint(x: 5.4, y: 2.25))
        mark.addQuadCurve(to: CGPoint(x: 1.5, y: 6.15), control: CGPoint(x: 1.5, y: 2.25))
        mark.closeSubpath()

        mark.addRoundedRect(in: CGRect(x: 2.5, y: 3.25, width: 15.5, height: 12.75),
                            cornerSize: CGSize(width: 2.85, height: 2.85))
        var hole = Path()
        hole.addArc(center: CGPoint(x: 10.25, y: 7.85), radius: 2.25,
                    startAngle: .degrees(120), endAngle: .degrees(60), clockwise: false)
        hole.addLine(to: CGPoint(x: 12.25, y: 13.05))
        hole.addQuadCurve(to: CGPoint(x: 11.95, y: 13.5), control: CGPoint(x: 12.4, y: 13.5))
        hole.addLine(to: CGPoint(x: 8.55, y: 13.5))
        hole.addQuadCurve(to: CGPoint(x: 8.25, y: 13.05), control: CGPoint(x: 8.1, y: 13.5))
        hole.closeSubpath()
        mark.addPath(hole)
        return mark.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 18, y: rect.height / 16))
    }

    @MainActor static var menuBarIcon: NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 16), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(VaultMark().path(in: rect).cgPath)
            context.fillPath(using: .evenOdd)
            return true
        }
        image.isTemplate = true
        return image
    }
}
