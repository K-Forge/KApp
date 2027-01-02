import SwiftUI

/// A change of floor as an elevator makes it: fast, through every floor in between. The arithmetic, apart from the
/// drawing so it is tested without a screen. `from` and `to` count floors from the lowest.
struct ElevatorRide: Equatable {
    let from: Int
    let to: Int
    let start: Date

    var goingUp: Bool { to > from }

    /// Longer for a longer way, and never so long that it is waited for.
    var duration: TimeInterval { min(0.3 + 0.09 * Double(abs(to - from)), 0.95) }

    /// Where the car is, in floors, easing out of one and into the other.
    func position(at date: Date) -> Double {
        let part = min(max(date.timeIntervalSince(start) / duration, 0), 1)
        let eased = part * part * (3 - 2 * part)
        return Double(from) + Double(to - from) * eased
    }
}

/// The floors going by. The ones already read show their shape, the others their name; Pulse says which floor is
/// passing and which way.
struct ElevatorRideView: View {
    let ride: ElevatorRide
    /// The lowest first.
    let floors: [BuildingFloor]
    let plans: [String: FloorPlan]
    let tint: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = FloorPalette(.bundled, dark: scheme == .dark)
        GeometryReader { proxy in
            TimelineView(.animation) { timeline in
                let position = ride.position(at: timeline.date)
                let passing = min(max(Int(position.rounded()), 0), floors.count - 1)
                ZStack {
                    palette.background
                    ForEach(floors.indices.filter { abs(Double($0) - position) < 1.2 }, id: \.self) { index in
                        slab(floors[index], palette)
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            // Higher floors come from above when the car goes up.
                            .offset(y: (position - Double(index)) * proxy.size.height)
                    }
                    pulse(floors[passing])
                }
            }
        }
        .clipped()
        .accessibilityElement()
        .accessibilityLabel(floors.indices.contains(ride.to) ? "Yendo a \(floors[ride.to].name)" : "Cambiando de piso")
    }

    private func slab(_ floor: BuildingFloor, _ palette: FloorPalette) -> some View {
        ZStack(alignment: .bottom) {
            if let plan = plans[floor.code] {
                Canvas { context, size in
                    let view = FloorViewport.fit(bounds: plan.drawnBounds, viewWidth: size.width, viewHeight: size.height, padding: 16)
                    for space in plan.placed {
                        var path = Path()
                        path.addLines(space.shape.map { CGPoint(x: view.screenX(Double($0.x)), y: view.screenY(Double($0.y))) })
                        path.closeSubpath()
                        context.fill(path, with: .color(palette.category(space.category)))
                        context.stroke(path, with: .color(palette.spaceStroke), lineWidth: 1)
                    }
                }
            } else {
                Text(floor.name).font(KType.section).foregroundStyle(KColor.textSoft)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // The slab between two floors.
            Rectangle().fill(tint.opacity(0.35)).frame(height: 10)
        }
    }

    private func pulse(_ floor: BuildingFloor) -> some View {
        VStack(spacing: 2) {
            Image(systemName: "chevron.up").opacity(ride.goingUp ? 1 : 0)
            Text(floor.code).font(KFont.fixed(floor.code.count > 2 ? 20 : 28, weight: .bold))
            Image(systemName: "chevron.down").opacity(ride.goingUp ? 0 : 1)
        }
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.white)
        .frame(width: 92, height: 92)
        .background(tint, in: Circle())
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
    }
}
