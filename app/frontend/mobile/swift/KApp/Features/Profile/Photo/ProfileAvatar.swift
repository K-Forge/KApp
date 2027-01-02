import SwiftUI

/// The round picture of a person: their photo from this phone, or their initials, or a person symbol. It is not a button.
struct ProfileAvatar: View {
    let photo: CGImage?
    let initials: String
    var size: CGFloat = 34
    /// Over the purple band (Inicio) or over a card (Perfil).
    var onBand = false
    /// With no photo, a figure of what the person is at the university, in place of their initials.
    var role: ProfileRole?
    /// A student's programme, as the university names it; what the figure carries follows it.
    var program: String?
    /// A student with every course of the plan passed: then, and only then, the mortarboard.
    var finished = false

    var body: some View {
        Group {
            if let photo {
                Image(decorative: photo, scale: 1).resizable().scaledToFill()
            } else if let badge = role.flatMap({ Self.badge($0, program: program, finished: finished) }) {
                RoleFigure(badge: badge, size: size)
            } else if initials.isEmpty {
                Image(systemName: "person.fill").font(.system(size: size * 0.45))
            } else {
                Text(initials).font(KFont.fixed(size * 0.38, weight: .semibold))
            }
        }
        .foregroundStyle(onBand ? Color.white : KColor.brandText)
        .frame(width: size, height: size)
        .background(Circle().fill(onBand ? Color.white.opacity(0.18) : KColor.brandText.opacity(0.12)))
        .clipShape(Circle())
        .overlay(Circle().stroke(onBand ? Color.white.opacity(0.28) : KColor.border, lineWidth: 1))
    }
}

extension ProfileAvatar {
    /// What the figure wears or carries: for a student, the thing of their programme beside it, or nothing when the
    /// programme is not known, and a mortarboard once every course is passed; for the others, a thing of the job. Nil
    /// keeps the initials.
    static func badge(_ role: ProfileRole, program: String? = nil, finished: Bool = false) -> RoleBadge? {
        switch role {
        case .student:
            if finished { return .cap }
            return program.flatMap(careerSymbol).map(RoleBadge.thing) ?? .plain
        case .professor: return .thing("book.fill")
        case .staff: return .thing("briefcase.fill")
        case .guest, .unassigned: return nil
        }
    }

    /// The Konrad's programmes (konradlorenz.edu.co and docs/pensums) by what their names say, since only Sistemas'
    /// code is known to be the university's. The order matters: the first that fits wins.
    private static let careers: [(words: [String], symbol: String)] = [
        (["seguridad y salud"], "cross.case.fill"),
        (["negocios internacionales"], "globe.americas.fill"),
        (["psicolog", "sexualidad", "trastornos"], "brain"),
        (["datos", "artificial"], "cpu"),
        (["sistemas"], "laptopcomputer"),
        (["software", "desarrollo"], "chevron.left.forwardslash.chevron.right"),
        (["industrial"], "gearshape.fill"),
        (["matematic"], "function"),
        (["marketing"], "megaphone.fill"),
        (["administracion", "gerencia"], "chart.bar.fill"),
    ]

    static func careerSymbol(_ program: String) -> String? {
        let name = program.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_CO"))
        return careers.first { career in career.words.contains { name.contains($0) } }?.symbol
    }
}

enum RoleBadge: Equatable {
    case cap
    /// The figure alone.
    case plain
    /// An SF Symbol beside the figure.
    case thing(String)
}

/// A plain figure, neither man nor woman, with its role.
private struct RoleFigure: View {
    let badge: RoleBadge
    let size: CGFloat

    var body: some View {
        ZStack {
            RoleBust(cap: badge == .cap).frame(width: size, height: size)
            if case .thing(let symbol) = badge {
                // Fitted whole in its disc, wide or tall, and the disc whole inside the avatar's circle.
                Image(systemName: symbol)
                    .resizable()
                    .scaledToFit()
                    // Bigger on a small avatar, where a fifth of it is too little to tell one career from another.
                    .frame(width: size * (size < 64 ? 0.30 : 0.22), height: size * (size < 64 ? 0.30 : 0.22))
                    // Its own ink: over the purple band the figure is white, and so is the disc in light mode.
                    .foregroundStyle(KColor.brandText)
                    .frame(width: size * (size < 64 ? 0.44 : 0.34), height: size * (size < 64 ? 0.44 : 0.34))
                    .background(KColor.surface, in: Circle())
                    .offset(x: size * 0.19, y: size * 0.19)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Head and shoulders in one drawing, in a hundred by hundred square; with `cap`, a mortarboard that sits on the head.
private struct RoleBust: Shape {
    let cap: Bool

    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 100
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * unit, y: rect.minY + y * unit) }
        func oval(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Path {
            Path(ellipseIn: CGRect(origin: point(x, y), size: CGSize(width: width * unit, height: height * unit)))
        }
        var path = oval(35, 33, 30, 32)
        // Shoulders, cut by the avatar's circle below.
        path = path.union(oval(21, 69, 58, 52))
        guard cap else { return path }
        var board = Path()
        board.addLines([point(50, 16), point(83, 30), point(50, 44), point(17, 30)])
        board.closeSubpath()
        // The crown, down over the top of the head, and the tassel hanging from the board's corner.
        var crown = Path()
        crown.addLines([point(34, 33), point(66, 33), point(65, 45), point(35, 45)])
        crown.closeSubpath()
        var tassel = Path()
        tassel.addRect(CGRect(origin: point(77, 30), size: CGSize(width: 3.5 * unit, height: 18 * unit)))
        return path.union(board).union(crown).union(tassel).union(oval(75, 45, 8, 9))
    }
}
