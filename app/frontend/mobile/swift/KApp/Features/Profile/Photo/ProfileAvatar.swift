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

    var body: some View {
        Group {
            if let photo {
                Image(decorative: photo, scale: 1).resizable().scaledToFill()
            } else if let badge = role.flatMap(Self.badge) {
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
    /// What is drawn with the figure: a mortarboard on its head for a student, a thing of the job beside it for the
    /// others. Nil keeps the initials.
    static func badge(_ role: ProfileRole) -> RoleBadge? {
        switch role {
        case .student: .cap
        case .professor: .book
        case .staff: .briefcase
        case .guest, .unassigned: nil
        }
    }
}

enum RoleBadge: String {
    case cap = "graduationcap.fill"
    case book = "book.fill"
    case briefcase = "briefcase.fill"
}

/// A plain figure, neither man nor woman, with its role.
private struct RoleFigure: View {
    let badge: RoleBadge
    let size: CGFloat

    var body: some View {
        ZStack {
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.46))
                .offset(x: badge == .cap ? 0 : -size * 0.07, y: badge == .cap ? size * 0.09 : 0)
            Image(systemName: badge.rawValue)
                .font(.system(size: size * (badge == .cap ? 0.38 : 0.28)))
                .offset(x: badge == .cap ? 0 : size * 0.2, y: badge == .cap ? -size * 0.2 : size * 0.16)
        }
        .accessibilityHidden(true)
    }
}
