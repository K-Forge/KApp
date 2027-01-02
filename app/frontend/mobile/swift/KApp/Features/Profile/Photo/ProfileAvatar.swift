import SwiftUI

/// The round picture of a person: their photo from this phone, or their initials, or a person symbol. It is not a button.
struct ProfileAvatar: View {
    let photo: CGImage?
    let initials: String
    var size: CGFloat = 34
    /// Over the purple band (Inicio) or over a card (Perfil).
    var onBand = false
    /// With no photo, a drawing of what the person is at the university, in place of their initials.
    var role: ProfileRole?
    /// A student's programme, as the university names it; the clothes and the background follow it.
    var program: String?
    /// A student with every course of the plan passed: then, and only then, the mortarboard.
    var finished = false

    var body: some View {
        Group {
            if let photo {
                Image(decorative: photo, scale: 1).resizable().scaledToFill()
            } else if let figure = role.flatMap({ AvatarFigure($0, program: program, finished: finished) }) {
                AvatarDrawing(figure: figure, small: size < 64)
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

/// Who is drawn: the same person for everyone, with other clothes and another background.
enum AvatarFigure: String, CaseIterable {
    case graduate, plain, systems, maths, industrial, safety, psychology
    case data, software, marketing, trade, management, professor, staff

    /// A student is drawn by their programme, and with the mortarboard only once every course is passed. Nil keeps
    /// the initials.
    init?(_ role: ProfileRole, program: String? = nil, finished: Bool = false) {
        switch role {
        case .student: self = finished ? .graduate : program.flatMap(Self.career) ?? .plain
        case .professor: self = .professor
        case .staff: self = .staff
        case .guest, .unassigned: return nil
        }
    }

    /// The Konrad's programmes (konradlorenz.edu.co and docs/pensums) by what their names say, since only Sistemas'
    /// code is known to be the university's. The order matters: the first that fits wins.
    private static let careers: [(words: [String], figure: AvatarFigure)] = [
        (["seguridad y salud"], .safety),
        (["negocios internacionales"], .trade),
        (["psicolog", "sexualidad", "trastornos"], .psychology),
        (["datos", "artificial"], .data),
        (["sistemas"], .systems),
        (["software", "desarrollo"], .software),
        (["industrial"], .industrial),
        (["matematic"], .maths),
        (["marketing"], .marketing),
        (["administracion", "gerencia"], .management),
    ]

    static func career(_ program: String) -> AvatarFigure? {
        let name = program.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_CO"))
        return careers.first { career in career.words.contains { name.contains($0) } }?.figure
    }

    /// The images that make the drawing, from back to front. Only the person (`avatar-base`) is shared. They are
    /// drawn by `tools/avatars`.
    /// A small avatar is one image of its own: no scenery or words, and the thing they hold larger.
    func layers(small: Bool = false) -> [String] {
        if small { return ["avatar-\(rawValue)-small"] }
        let own = { (piece: String) in "avatar-\(rawValue)-\(piece)" }
        return [own("background"), own("clothes"), "avatar-base", own("extras"), own("object")]
    }
}

/// The pieces of a figure, one over another.
private struct AvatarDrawing: View {
    let figure: AvatarFigure
    let small: Bool

    var body: some View {
        ZStack {
            ForEach(figure.layers(small: small), id: \.self) { Image($0).resizable().scaledToFit() }
        }
        .accessibilityHidden(true)
    }
}
