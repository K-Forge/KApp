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

/// The two strokes of the tread, over the sole.
struct HandTread: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.minX + (x + 9.5) / 19 * rect.width, y: rect.minY + (y + 16) / 33 * rect.height)
        }
        var path = Path()
        path.move(to: p(-5.6, -8.4))
        path.addCurve(to: p(5.8, -8.2), control1: p(-2, -10.2), control2: p(2.6, -10))
        path.move(to: p(-5.2, -3.6))
        path.addCurve(to: p(5, -3.2), control1: p(-1.8, -5), control2: p(2.2, -4.8))
        return path
    }
}

/// "On air": a dot and two uneven arcs at each side.
struct HandLive: View {
    let side: CGFloat

    var body: some View {
        ZStack {
            Arcs().stroke(style: StrokeStyle(lineWidth: side * 0.075, lineCap: .round))
            Dot()
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    /// In a 32 by 32 box.
    private static func point(_ x: Double, _ y: Double, _ rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + x / 32 * rect.width, y: rect.minY + y / 32 * rect.height)
    }

    private struct Dot: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: point(16.3, 12.4, rect))
            path.addCurve(to: point(19.8, 16.1, rect), control1: point(18.5, 12.2, rect), control2: point(20, 13.9, rect))
            path.addCurve(to: point(15.9, 19.6, rect), control1: point(19.7, 18.2, rect), control2: point(18, 19.7, rect))
            path.addCurve(to: point(12.4, 15.7, rect), control1: point(13.7, 19.5, rect), control2: point(12.3, 17.8, rect))
            path.addCurve(to: point(16.3, 12.4, rect), control1: point(12.5, 13.8, rect), control2: point(14.1, 12.5, rect))
            return path
        }
    }

    private struct Arcs: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            func curve(_ from: (Double, Double), _ a: (Double, Double), _ b: (Double, Double), _ to: (Double, Double)) {
                path.move(to: point(from.0, from.1, rect))
                path.addCurve(to: point(to.0, to.1, rect), control1: point(a.0, a.1, rect), control2: point(b.0, b.1, rect))
            }
            curve((10.2, 10.5), (7.6, 13.6), (7.7, 18.4), (10.4, 21.4))
            curve((22, 10.2), (24.7, 13.4), (24.8, 18.3), (22.1, 21.6))
            curve((5.6, 6.6), (1, 11.8), (1.2, 20.3), (6, 25.4))
            curve((26.3, 6.3), (31, 11.4), (30.9, 20.2), (26.1, 25.5))
            return path
        }
    }
}
