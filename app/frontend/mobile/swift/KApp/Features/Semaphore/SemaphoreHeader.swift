import SwiftUI

/// Semáforo's own band: the crest, its name, a tank filled up to how much of the plan is passed and the three
/// lights with their credits. A light that is on leaves only its courses standing out; touching it again turns it
/// off. Once the canvas or the list is moved it shrinks to one row, so that it takes no room from them; a touch on
/// the name opens it again.
struct SemaphoreHeader: View {
    let topInset: CGFloat
    /// Nil until the semáforo is read: the band then has only its name.
    let tally: SemaphoreTally?
    /// Off while painting a plan: the canvas needs the room.
    let showsLights: Bool
    @Binding var collapsed: Bool
    @Binding var light: SemaphoreLight?

    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var small: Bool { collapsed || !showsLights }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                crest
                // Not a button: "Semáforo" is already the name of one, the tab's.
                VStack(alignment: .leading, spacing: 2) {
                    Text("Semáforo")
                        .font(KType.bandTitle)
                        .tracking(-0.4)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    // What the tank's figure is of.
                    if tally != nil, !small {
                        Text("del plan aprobado")
                            .font(KType.meta)
                            .foregroundStyle(KColor.onBrandSoft)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: KMetrics.buttonHeight, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { collapsed = false }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityAction { collapsed = false }
                if let tally {
                    if !small {
                        SemaphoreTank(percent: tally.percent)
                    } else if showsLights {
                        HStack(spacing: 0) {
                            ForEach(SemaphoreLight.allCases) { lamp($0, tally, labelled: false) }
                        }
                    }
                }
            }
            if let tally, !small {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(SemaphoreLight.allCases) { lamp($0, tally, labelled: true) }
                }
            }
        }
        .padding(.horizontal, KMetrics.screenPadding)
        .padding(.top, topInset + 4)
        .padding(.bottom, small ? 8 : 12)
        .frame(maxWidth: .infinity)
        .background(KColor.brand)
        .clipped()
        .animation(reduceMotion ? nil : .snappy, value: small)
        .sensoryFeedback(.selection, trigger: light)
    }

    private var crest: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(KColor.crestTile)
            .frame(width: 40, height: 40)
            .overlay(Image("KonradLogo").resizable().scaledToFit().frame(width: 30, height: 30))
            .accessibilityLabel("Escudo de la Fundación Universitaria Konrad Lorenz")
    }

    /// A big light with its name under it; in the shrunk band, a small one alone.
    private func lamp(_ which: SemaphoreLight, _ tally: SemaphoreTally, labelled: Bool) -> some View {
        let on = light == which
        let colour: Color = switch which {
        case .pending: Color(hex: 0xFF7B7D)
        case .inProgress: KColor.inProgress
        case .passed: Color(hex: 0x6BBE6B)
        }
        let size: CGFloat = labelled ? 56 : 32
        return Button { light = on ? nil : which } label: {
            VStack(spacing: 4) {
                Text("\(tally.credits(which))")
                    .font(KFont.fixed(labelled ? 20 : 13, weight: .bold))
                    .foregroundStyle(Color(hex: 0x1C1420))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: size, height: size)
                    .background(Circle().fill(colour).matchedGeometryEffect(id: which, in: space))
                    .overlay(Circle().stroke(Color.white, lineWidth: on ? 3 : 0))
                    .shadow(color: on ? colour : .clear, radius: 10)
                if labelled {
                    // It grows with the person's letter.
                    Text(which.title)
                        .font(KType.label)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: labelled ? .infinity : nil, minHeight: KMetrics.buttonHeight)
            .frame(minWidth: KMetrics.buttonHeight)
            // With one light on, the others dim.
            .opacity(light == nil || on ? 1 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(which.title): \(tally.credits(which)) créditos")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// The plan as a tank: the liquid rises to the percent passed and its surface keeps moving gently. Still with
/// "reduce motion".
private struct SemaphoreTank: View {
    let percent: Int
    @State private var level = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let size: CGFloat = 84
    /// Seconds for one wave to pass.
    private static let period = 3.0

    var body: some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.14))
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { time in
                let turn = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.period) / Self.period
                Liquid(level: level, phase: reduceMotion ? 0 : turn * 2 * .pi)
                    .fill(KColor.passed)
                    .clipShape(Circle())
            }
            Text("\(percent) %")
                .font(KFont.fixed(22, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: Self.size, height: Self.size)
        .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 2))
        .onAppear { fill() }
        .onChange(of: percent) { fill() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(percent) por ciento del plan aprobado")
    }

    private func fill() {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.9, bounce: 0.3)) { level = Double(percent) / 100 }
    }
}

/// A body of liquid filled to `level` (0 to 1), with a wave on top.
private struct Liquid: Shape {
    var level: Double
    /// Set frame by frame by the timeline, never animated: the level is what springs.
    let phase: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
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
