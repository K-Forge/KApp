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

    static let prefix = "pick-"

    /// The picker's copy is the original photo, with its place and its date: it is deleted as soon as it is read, but an app closed
    /// before that leaves it in the temporary folder. Whatever is left from before is deleted when the sheet opens, except `keeping`.
    static func removeLeftovers(in folder: URL = FileManager.default.temporaryDirectory, keeping: Set<URL> = []) {
        let manager = FileManager.default
        let kept = Set(keeping.map { $0.standardizedFileURL })
        for file in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        where file.lastPathComponent.hasPrefix(prefix) && !kept.contains(file.standardizedFileURL) {
            try? manager.removeItem(at: file)
        }
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent("\(prefix)\(UUID().uuidString)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedPicture(url: copy)
        }
    }
}

/// "Tu foto" (#459): pick one, adjust it, take it off. It lives on this phone only, and the sheet says so.
struct ProfilePhotoSheet: View {
    let model: ProfilePhotoModel
    let initials: String
    /// What the figure without a photo shows, as on Inicio.
    var role: ProfileRole?
    var program: String?
    var finished = false
    let onClose: () -> Void

    @State private var choice: PhotosPickerItem?
    @State private var confirmingRemoval = false
    @State private var transfer: Task<Void, Never>?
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
        // Sliding the sheet down is the gesture of dragging the photo down; Cancelar is the way out of Ajustar. Nor while it is kept.
        .interactiveDismissDisabled(model.adjusting != nil || (model.busy && !model.picking))
        .onAppear { if !model.picking { PickedPicture.removeLeftovers() } }
    }

    private var options: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("Tu foto").font(KType.subject).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
                ProfileAvatar(photo: model.image, initials: initials, size: 120, role: role, program: program, finished: finished)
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
                if model.picking {
                    VStack(spacing: 6) {
                        ProgressView().accessibilityLabel("Trayendo la foto")
                        Text("Trayendo la foto…").font(KType.meta).foregroundStyle(KColor.textSoft)
                        Button("Cancelar") {
                            transfer?.cancel()
                            model.cancelPick()
                        }
                        .font(KType.link).tint(KColor.action).frame(minHeight: 44)
                    }
                } else if model.busy {
                    ProgressView().accessibilityLabel("Un momento")
                }
                Button("Listo", action: onClose).font(KType.link).tint(KColor.action).frame(minHeight: 44)
                    .disabled(model.busy && !model.picking)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background(KColor.background.ignoresSafeArea())
        .onChange(of: choice) { _, item in
            guard let item else { return }
            choice = nil
            // The turn is taken now, before the picture is brought over: a slow one never counts as newer than one chosen after it.
            let turn = model.beginPick()
            transfer = Task {
                if let picked = try? await item.loadTransferable(type: PickedPicture.self) {
                    await model.pick(picked.url, turn: turn)
                } else {
                    model.pickFailed(turn: turn)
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
