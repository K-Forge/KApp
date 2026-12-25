import SwiftUI

/// One course on the canvas: filled when it is taken, a ring while it is being taken, an outline
/// while it is ahead, red when it must be repeated. Its semester sits in the corner. Far out it is
/// only its colour: names and credits do not fit. Its text keeps one size, since the canvas is
/// geometry and zoom is how it is read larger; the Lista is for large type.
struct CourseBoxView: View {
    let item: SemaphoreItem
    let semester: Int?
    let colouring: CanvasColouring
    let far: Bool
    let size: CGSize
    /// Not part of the tapped course's chain: faded so the chain stands out.
    var dim = false
    /// The course tapped: a ring in the action colour, since tapping is what the student does to it.
    var selected = false
    /// Said after the rest: which elective a slot has, and that it is no longer offered.
    var spoken = ""
    /// What VoiceOver's default action does: it cannot tap at a coordinate.
    var onSelect: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    private var dark: Bool { scheme == .dark }
    private var sem: SemesterColour { SemesterColors.of(semester, dark: dark) }
    private var taken: Bool { item.status == .passed || item.status == .inProgress }
    private var bySemester: Bool { colouring == .semester }

    private var fill: Color {
        if let filled = SemaphoreStyle.filled(item.status, dark: dark), !bySemester || item.status == .failed {
            return Color(rgb: filled.fill)
        }
        if taken { return Color(rgb: sem.fill) }
        return KColor.surface
    }

    private var text: Color {
        if let filled = SemaphoreStyle.filled(item.status, dark: dark), !bySemester || item.status == .failed {
            return Color(rgb: filled.text)
        }
        return taken ? Color(rgb: sem.onFill) : KColor.text
    }

    private var edge: Color {
        if let filled = SemaphoreStyle.filled(item.status, dark: dark), !bySemester || item.status == .failed {
            return Color(rgb: filled.fill)
        }
        if taken || bySemester { return Color(rgb: sem.fill) }
        return SemaphoreStyle.edge(item.status)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            shape.fill(fill)
            shape.strokeBorder(edge, lineWidth: 3)
            if item.status == .inProgress {
                shape.strokeBorder(edge, lineWidth: 3).padding(-6)
            }
            if !far {
                Text("\(item.displayName) (\(item.course.credits))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(text)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.horizontal, 7)
            }
            if let glyph = SemaphoreStyle.glyph(item.status) {
                Image(systemName: glyph)
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(5)
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(KColor.action, lineWidth: 4).padding(-8)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let semester {
                Text(romanSemester(semester))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color(rgb: sem.onFill))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(rgb: sem.fill), in: Capsule())
                    .overlay(Capsule().stroke(KColor.background, lineWidth: 1))
                    .offset(x: 12, y: -12)
            }
        }
        .opacity(dim ? 0.16 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SemaphoreStyle.accessibilityLabel(item, semester: semester) + spoken)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { onSelect() }
    }
}
