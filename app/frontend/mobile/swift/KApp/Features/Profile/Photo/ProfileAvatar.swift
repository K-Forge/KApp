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
    /// What the figure wears or carries: a mortarboard on its head for a student, a thing of the job beside it for the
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

enum RoleBadge: Equatable {
    case cap
    case book
    case briefcase
}

/// A plain figure, neither man nor woman, with its role.
private struct RoleFigure: View {
    let badge: RoleBadge
    let size: CGFloat

    var body: some View {
        ZStack {
            RoleBust(cap: badge == .cap).frame(width: size, height: size)
            if badge != .cap {
                Image(systemName: badge == .book ? "book.fill" : "briefcase.fill")
                    .font(.system(size: size * 0.24))
                    .padding(size * 0.05)
                    .background(KColor.surface, in: Circle())
                    .offset(x: size * 0.24, y: size * 0.24)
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
