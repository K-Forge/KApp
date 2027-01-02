import SwiftUI

/// The Pulse's own marks, drawn by hand for KApp: no symbol library and nobody else's licence.

/// One shoe print, toes up: a sole with a waist and its heel. Drawn in a 19 by 33 box.
struct HandSole: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.minX + (x + 9.5) / 19 * rect.width, y: rect.minY + (y + 16) / 33 * rect.height)
        }
        var path = Path()
        path.move(to: p(-1.5, -15.5))
        path.addCurve(to: p(9.3, -5), control1: p(5, -16.5), control2: p(9.6, -11.5))
        path.addCurve(to: p(5.4, 5.2), control1: p(9.1, -0.5), control2: p(6.2, 1.6))
        path.addCurve(to: p(1, 6.4), control1: p(5.1, 6.4), control2: p(3.6, 6.6))
        path.addCurve(to: p(-5.8, 5.4), control1: p(-2.4, 6.3), control2: p(-5.2, 6.9))
        path.addCurve(to: p(-9, -5.8), control1: p(-6.4, 2.4), control2: p(-8.6, -0.8))
        path.addCurve(to: p(-1.5, -15.5), control1: p(-9.4, -11), control2: p(-6.6, -15))
        path.closeSubpath()
        path.move(to: p(-5.4, 9.6))
        path.addCurve(to: p(5, 9.7), control1: p(-2, 8.8), control2: p(2.6, 8.9))
        path.addCurve(to: p(-0.2, 16.7), control1: p(5.8, 13.6), control2: p(3.6, 16.8))
        path.addCurve(to: p(-5.4, 9.6), control1: p(-4.2, 16.8), control2: p(-6.4, 13.5))
        path.closeSubpath()
        return path
    }
}

/// An event: a pennant on its pole, waving. Nothing that reads as a broadcast.
struct HandFlag: View {
    let side: CGFloat

    var body: some View {
        ZStack {
            Cloth().fill()
            Cloth().stroke(style: line)
            Pole().stroke(style: line)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    private var line: StrokeStyle { StrokeStyle(lineWidth: side * 0.08, lineCap: .round, lineJoin: .round) }

    /// In a 32 by 32 box.
    private static func point(_ x: Double, _ y: Double, _ rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + x / 32 * rect.width, y: rect.minY + y / 32 * rect.height)
    }

    private struct Pole: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: point(8.4, 28.6, rect))
            path.addCurve(to: point(8.2, 4.2, rect), control1: point(8, 20.5, rect), control2: point(7.9, 12, rect))
            return path
        }
    }

    private struct Cloth: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: point(8.3, 5.4, rect))
            path.addCurve(to: point(26, 6.2, rect), control1: point(13.5, 3, rect), control2: point(16.5, 8.6, rect))
            path.addCurve(to: point(26.2, 16.8, rect), control1: point(24, 9.8, rect), control2: point(23.6, 13.4, rect))
            path.addCurve(to: point(8.4, 17.4, rect), control1: point(17, 19.6, rect), control2: point(14.2, 14.6, rect))
            path.closeSubpath()
            return path
        }
    }
}
