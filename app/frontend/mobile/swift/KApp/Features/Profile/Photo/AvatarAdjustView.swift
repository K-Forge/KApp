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
    @State private var framing: AvatarFraming
    /// Which gestures are still going on: a cancelled one never says so, which only delays settling (what is held is never lost).
    @State private var dragging = false
    @State private var pinching = false
    @GestureState private var drag = CGSize.zero
    @GestureState private var pinch: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize

    private var crop: AvatarCrop { framing.live(drag: drag, zoom: pinch) }

    init(picture: CGImage, message: String? = nil, busy: Bool = false, onSave: @escaping (AvatarCrop) -> Void, onCancel: @escaping () -> Void) {
        self.picture = picture
        self.message = message
        self.busy = busy
        self.onSave = onSave
        self.onCancel = onCancel
        _framing = State(initialValue: AvatarFraming(AvatarCrop(imageWidth: picture.width, imageHeight: picture.height, frame: Self.frame)))
    }

    var body: some View {
        // The frame is outside the scroll view: with large text the page scrolls, and a finger that drags the photo must never
        // compete with it. Only the controls below the frame scroll.
        VStack(spacing: 18) {
            Text("Ajustar foto").font(KType.subject).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                .padding(.top, 24)
            framed
            ScrollView {
                VStack(spacing: 18) {
                Text("Arrastra para moverla y pellizca, o usa la barra, para acercarla.")
                    .font(KType.body).foregroundStyle(.white.opacity(0.78)).multilineTextAlignment(.center)
                VStack(spacing: 4) {
                    Slider(value: Binding(get: { crop.zoom }, set: { framing.replace(with: crop.zoomed(to: $0)) }), in: 1...AvatarCrop.maxZoom)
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
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(red: 0.11, green: 0.08, blue: 0.17).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .onAppear { if let message { announce(message) } }
        .onChange(of: message) { _, new in if let new { announce(new) } }
    }

    /// The notice is not found by a person who cannot see it: VoiceOver says it when it appears.
    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }

    /// Side by side normally; stacked at accessibility sizes so "Guardar" never breaks in two.
    private var buttons: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button(action: onCancel) {
                Text("Cancelar").font(KType.rowTitle).foregroundStyle(.white.opacity(busy ? 0.4 : 1)).frame(maxWidth: .infinity, minHeight: 44)
            }
            .disabled(busy)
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
                .onChanged { _ in dragging = true }
                .onEnded { value in
                    dragging = false
                    framing.dragEnded(value.translation, pinchRunning: pinching)
                }
        )
        .simultaneousGesture(
            MagnifyGesture()
                .updating($pinch) { value, state, _ in state = value.magnification }
                .onChanged { _ in pinching = true }
                .onEnded { value in
                    pinching = false
                    framing.pinchEnded(value.magnification, dragRunning: dragging)
                }
        )
        .accessibilityElement()
        .accessibilityLabel("Foto, dentro del círculo")
        .accessibilityValue("Acercada al \(Int((crop.zoom * 100).rounded())) %. Movida \(Int(crop.offsetX.rounded())) en horizontal y \(Int(crop.offsetY.rounded())) en vertical.")
        .accessibilityIdentifier("avatar-frame")
        .accessibilityHint("Mueve la foto con las acciones y acércala con la barra.")
        .accessibilityAction(named: "Mover a la izquierda") { framing.replace(with: crop.moved(dx: -Self.step)) }
        .accessibilityAction(named: "Mover a la derecha") { framing.replace(with: crop.moved(dx: Self.step)) }
        .accessibilityAction(named: "Mover hacia arriba") { framing.replace(with: crop.moved(dy: -Self.step)) }
        .accessibilityAction(named: "Mover hacia abajo") { framing.replace(with: crop.moved(dy: Self.step)) }
    }
}
