import SwiftUI

/// Ajustar (#459): the picked picture inside a round frame, to drag and pinch, or to zoom with the bar, until the face sits right.
/// Guardar hands back the framing; `AvatarCrop` says which part of the picture that keeps. As on Android (`AvatarAdjust.kt`).
///
/// For VoiceOver the bar is a slider that adjusts by swipes, and the picture moves with the rotor's actions: nothing here needs a
/// two-finger gesture.
struct AvatarAdjustView: View {
    let picture: CGImage
    /// What went wrong while keeping it (shown here, with the picture and its framing still in place), and whether it is being kept.
    var message: String?
    var busy = false
    let onSave: (AvatarCrop) -> Void
    let onCancel: () -> Void

    static let frame: CGFloat = 300
    private static let step: CGFloat = 24

    /// The framing as of the last finished gesture; what is on screen is `crop` plus the gesture in progress. The two gesture states
    /// go back to nothing by themselves, even when the system cancels a gesture, so the next one never starts with a jump.
    @State private var settled: AvatarCrop
    @GestureState private var drag = CGSize.zero
    @GestureState private var pinch: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize

    private var crop: AvatarCrop { settled.moved(zoomBy: pinch, dx: drag.width, dy: drag.height) }

    init(picture: CGImage, message: String? = nil, busy: Bool = false, onSave: @escaping (AvatarCrop) -> Void, onCancel: @escaping () -> Void) {
        self.picture = picture
        self.message = message
        self.busy = busy
        self.onSave = onSave
        self.onCancel = onCancel
        _settled = State(initialValue: AvatarCrop(imageWidth: picture.width, imageHeight: picture.height, frame: Self.frame))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("Ajustar foto").font(KType.subject).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                Text("Arrastra para moverla y pellizca, o usa la barra, para acercarla.")
                    .font(KType.body).foregroundStyle(.white.opacity(0.78)).multilineTextAlignment(.center)
                framed
                VStack(spacing: 4) {
                    Slider(value: Binding(get: { crop.zoom }, set: { settled = crop.zoomed(to: $0) }), in: 1...AvatarCrop.maxZoom)
                        .tint(.white)
                        .accessibilityLabel("Acercar")
                        .accessibilityValue("\(Int((crop.zoom * 100).rounded())) %")
                    HStack {
                        Image(systemName: "minus.magnifyingglass").accessibilityHidden(true)
                        Spacer()
                        Image(systemName: "plus.magnifyingglass").accessibilityHidden(true)
                    }
                    .font(KType.meta).foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: Self.frame)
                if let message {
                    Text(message).font(KType.body).foregroundStyle(.white).multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isStaticText)
                }
                buttons
                    .frame(maxWidth: Self.frame + 40)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background(Color(red: 0.11, green: 0.08, blue: 0.17).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }

    /// Side by side normally; stacked at accessibility sizes so "Guardar" never breaks in two.
    private var buttons: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button(action: onCancel) {
                Text("Cancelar").font(KType.rowTitle).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 44)
            }
            PrimaryButton(title: "Guardar", height: typeSize.isAccessibilitySize ? 76 : KMetrics.buttonHeight) { onSave(crop) }
                .disabled(busy)
        }
    }

    private var framed: some View {
        let width = CGFloat(picture.width) * crop.scale, height = CGFloat(picture.height) * crop.scale
        return ZStack {
            Image(decorative: picture, scale: 1)
                .resizable()
                .frame(width: width, height: height)
                .offset(x: crop.offsetX, y: crop.offsetY)
                .frame(width: Self.frame, height: Self.frame)
                .clipped()
            // Everything outside the circle is dimmed: the photo is round on Perfil.
            Canvas { context, size in
                var path = Path(CGRect(origin: .zero, size: size))
                path.addEllipse(in: CGRect(origin: .zero, size: size))
                context.fill(path, with: .color(.black.opacity(0.55)), style: FillStyle(eoFill: true))
                context.stroke(Path(ellipseIn: CGRect(origin: .zero, size: size)), with: .color(.white), lineWidth: 2)
            }
            .frame(width: Self.frame, height: Self.frame)
            .allowsHitTesting(false)
        }
        .frame(width: Self.frame, height: Self.frame)
        .contentShape(Rectangle())
        .gesture(
            DragGesture()
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded { value in settled = settled.moved(dx: value.translation.width, dy: value.translation.height) }
        )
        .simultaneousGesture(
            MagnifyGesture()
                .updating($pinch) { value, state, _ in state = value.magnification }
                .onEnded { value in settled = settled.moved(zoomBy: value.magnification) }
        )
        .accessibilityElement()
        .accessibilityLabel("Foto, dentro del círculo")
        .accessibilityHint("Mueve la foto con las acciones y acércala con la barra.")
        .accessibilityAction(named: "Mover a la izquierda") { settled = settled.moved(dx: -Self.step) }
        .accessibilityAction(named: "Mover a la derecha") { settled = settled.moved(dx: Self.step) }
        .accessibilityAction(named: "Mover hacia arriba") { settled = settled.moved(dy: -Self.step) }
        .accessibilityAction(named: "Mover hacia abajo") { settled = settled.moved(dy: Self.step) }
    }
}
