import SwiftUI

/// The round picture of a person: their photo from this phone, or their initials, or a person symbol. It is not a button.
struct ProfileAvatar: View {
    let photo: CGImage?
    let initials: String
    var size: CGFloat = 34
    /// Over the purple band (Inicio) or over a card (Perfil).
    var onBand = false

    var body: some View {
        Group {
            if let photo {
                Image(decorative: photo, scale: 1).resizable().scaledToFill()
            } else if initials.isEmpty {
                Image(systemName: "person.fill").font(.system(size: size * 0.45))
            } else {
                Text(initials).font(.system(size: size * 0.38, weight: .semibold))
            }
        }
        .foregroundStyle(onBand ? Color.white : KColor.brandText)
        .frame(width: size, height: size)
        .background(Circle().fill(onBand ? Color.white.opacity(0.18) : KColor.brandText.opacity(0.12)))
        .clipShape(Circle())
        .overlay(Circle().stroke(onBand ? Color.white.opacity(0.28) : KColor.border, lineWidth: 1))
    }
}
