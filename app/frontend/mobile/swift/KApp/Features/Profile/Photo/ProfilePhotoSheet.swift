import PhotosUI
import SwiftUI

/// The words of the profile photo. "Tú", and always the same sentence about where it lives.
enum ProfilePhotoText {
    static let onlyHere = "Tu foto se queda solo en este teléfono y se pierde si borras la app."

    static func problem(_ problem: ProfilePhotoModel.Problem) -> String {
        switch problem {
        case .picture(.damaged): "Esa foto está dañada o incompleta. Elige otra."
        case .picture(.tooSmall): "Esa foto es muy pequeña o muy angosta para usarla. Elige otra."
        case .picture(.unreadable): "No pudimos leer esa foto. Elige otra."
        case .couldNotSave: "No pudimos guardar la foto. Inténtalo otra vez."
        case .couldNotRemove: "No pudimos borrar la foto de este teléfono. Inténtalo otra vez."
        }
    }
}

/// A picture the picker handed over, copied to a file of our own: the model reads it, then deletes it. It is never asked of the
/// gallery as a whole, so the phone asks for no permission.
struct PickedPicture: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent("pick-\(UUID().uuidString)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedPicture(url: copy)
        }
    }
}

/// "Tu foto" (#459): pick one, adjust it, take it off. It lives on this phone only, and the sheet says so.
struct ProfilePhotoSheet: View {
    let model: ProfilePhotoModel
    let initials: String
    let onClose: () -> Void

    @State private var choice: PhotosPickerItem?
    @State private var confirmingRemoval = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if let picture = model.adjusting {
                AvatarAdjustView(
                    picture: picture.image,
                    message: model.problem.map(ProfilePhotoText.problem),
                    busy: model.busy,
                    onSave: { crop in Task { await model.save(crop) } },
                    onCancel: model.cancelAdjust
                )
                .id(picture.id)
            } else {
                options
            }
        }
        .interactiveDismissDisabled(model.busy)
    }

    private var options: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("Tu foto").font(KType.subject).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
                ProfileAvatar(photo: model.image, initials: initials, size: 120)
                    .accessibilityHidden(true)
                Text(ProfilePhotoText.onlyHere)
                    .font(KType.body).foregroundStyle(KColor.textSoft).multilineTextAlignment(.center)
                if let problem = model.problem {
                    InlineMessage(kind: .error, text: ProfilePhotoText.problem(problem), onDismiss: model.dismissProblem)
                }
                VStack(spacing: 10) {
                    PhotosPicker(selection: $choice, matching: .images) {
                        HStack(spacing: 8) {
                            Image(systemName: "photo")
                            Text(model.hasPhoto ? "Cambiar foto" : "Elegir una foto").font(KType.rowTitle)
                        }
                        .foregroundStyle(KColor.onAction)
                        .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? 76 : KMetrics.buttonHeight)
                        .background(KColor.actionFill, in: RoundedRectangle(cornerRadius: KMetrics.buttonRadius, style: .continuous))
                    }
                    .disabled(model.busy)
                    if model.hasPhoto {
                        SecondaryButton(title: "Ajustar foto", systemImage: "crop") { Task { await model.adjustAgain() } }
                            .disabled(model.busy)
                        SecondaryButton(title: "Quitar foto", systemImage: "trash", tint: KColor.error) { confirmingRemoval = true }
                            .disabled(model.busy)
                    }
                }
                if model.busy { ProgressView().accessibilityLabel("Un momento") }
                Button("Listo", action: onClose).font(KType.link).tint(KColor.action).frame(minHeight: 44)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background(KColor.background.ignoresSafeArea())
        .onChange(of: choice) { _, item in
            guard let item else { return }
            choice = nil
            Task {
                if let picked = try? await item.loadTransferable(type: PickedPicture.self) {
                    await model.pick(picked.url)
                } else {
                    model.pickFailed()
                }
            }
        }
        .confirmationDialog("¿Quitar tu foto?", isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button("Quitar foto", role: .destructive) { Task { await model.remove() } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Se borra de este teléfono. Podrás elegir otra cuando quieras.")
        }
    }
}
