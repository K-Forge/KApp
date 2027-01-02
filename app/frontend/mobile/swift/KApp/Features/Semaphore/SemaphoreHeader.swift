import SwiftUI

/// Semáforo's own band: its name, a tank that fills up to how much of the plan is passed, and the three lights
/// with their credits. A light that is on leaves only its courses standing out; touching it again turns it off.
struct SemaphoreHeader: View {
    let topInset: CGFloat
    /// Nil until the semáforo is read: the band then has only its name.
    let tally: SemaphoreTally?
    /// Off while painting a plan: the canvas needs the room.
    let showsLights: Bool
    @Binding var light: SemaphoreLight?

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Text("Semáforo")
                    .font(KType.bandTitle)
                    .tracking(-0.4)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let tally { SemaphoreTank(percent: tally.percent) }
            }
            .frame(minHeight: 52)
            if let tally, showsLights {
                HStack(spacing: 8) {
                    ForEach(SemaphoreLight.allCases) { lamp($0, tally) }
                }
            }
        }
        .padding(.horizontal, KMetrics.screenPadding)
        .padding(.top, topInset + 4)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .background(KColor.brand)
        .sensoryFeedback(.selection, trigger: light)
    }

    private func lamp(_ which: SemaphoreLight, _ tally: SemaphoreTally) -> some View {
        let on = light == which
        let colour: Color = switch which {
        case .pending: Color(hex: 0xFF7B7D)
        case .inProgress: KColor.inProgress
        case .passed: Color(hex: 0x6BBE6B)
        }
        return Button { light = on ? nil : which } label: {
            HStack(spacing: 6) {
                Text("\(tally.credits(which))")
                    .font(KFont.fixed(15, weight: .bold))
                    .foregroundStyle(Color(hex: 0x1C1420))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(colour))
                    .shadow(color: on ? colour : .clear, radius: 8)
                Text(which.title)
                    .font(KFont.fixed(12, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: KMetrics.buttonHeight)
            .background(Capsule().fill(Color.white.opacity(on ? 0.22 : 0.08)))
            // With one light on, the others dim.
            .opacity(light == nil || on ? 1 : 0.5)
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(which.title): \(tally.credits(which)) créditos")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// The plan as a tank: the liquid rises to the percent passed and sloshes when touched. It moves only then,
/// never on its own, and not at all with "reduce motion".
private struct SemaphoreTank: View {
    let percent: Int
    @State private var level = 0.0
    @State private var phase = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.14))
            Liquid(level: level, phase: phase)
                .fill(KColor.passed)
                .clipShape(Circle())
            Text("\(percent) %")
                .font(KFont.fixed(15, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: 52, height: 52)
        .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 1))
        .contentShape(Circle())
        .onTapGesture { move() }
        .onAppear { move() }
        .onChange(of: percent) { move() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(percent) por ciento del plan aprobado")
    }

    private func move() {
        let target = Double(percent) / 100
        guard !reduceMotion else {
            level = target
            return
        }
        withAnimation(.spring(duration: 0.9, bounce: 0.3)) { level = target }
        withAnimation(.easeOut(duration: 1.4)) { phase += 2 * .pi }
    }
}

/// A body of liquid filled to `level` (0 to 1), with a wave on top.
private struct Liquid: Shape {
    var level: Double
    var phase: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(level, phase) }
        set { (level, phase) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let surface = rect.maxY - rect.height * level
        // No wave on an empty or a full tank: there is no surface to move.
        let height = level <= 0 || level >= 1 ? 0 : rect.height * 0.05
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for step in 0...24 {
            let t = Double(step) / 24
            path.addLine(to: CGPoint(x: rect.minX + rect.width * t, y: surface + height * sin(phase + t * 2 * .pi)))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
