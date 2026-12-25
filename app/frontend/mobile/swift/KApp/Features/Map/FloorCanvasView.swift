import SwiftUI

/// Any floor, drawn from the map API with the shared style: starts fitted to what is drawn, and
/// pans, pinch-zooms, zooms in on a double tap and with its + and - buttons. A tap on a space hands
/// it to `onSelect`, a tap on nothing hands nil, and the space whose code is `selected` is outlined
/// on top of everything. With a `focus` the view opens centred on that space instead of on the
/// whole floor.
struct FloorCanvasView: View {
    let plan: FloorPlan
    var style: MapStyle = .bundled
    var selected: String?
    /// The space the view opens centred on, when it is drawn. The view still fits the floor when it is not.
    var focus: String?
    /// What the floating tab bar takes at the bottom, so the zoom buttons are never under it.
    var bottomInset: CGFloat = 0
    var onSelect: (FloorSpace?) -> Void = { _ in }

    /// Where the fingers took the drawing; nil while it is where it starts. Back to nil whenever the
    /// floor, the space asked for or the size of the view changes.
    @State private var moved: FloorViewport?
    /// What the fingers are doing right now. A gesture the system cancels (an alert, the swipe back)
    /// resets these by itself and leaves `moved` as it was, so the next drag never starts with a jump.
    @GestureState private var dragging = CGSize.zero
    @GestureState private var pinching: FloorViewport.Pinch?
    @Environment(\.colorScheme) private var scheme
    /// 1 at the standard text size: the plan's labels grow with the system's, up to a limit past which
    /// they would hide each other; the Lista is the way to read everything at the largest sizes.
    @ScaledMetric(relativeTo: .caption) private var textScale = 1.0

    private let padding = 16.0

    var body: some View {
        GeometryReader { proxy in
            content(proxy.size)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .onChange(of: proxy.size) { moved = nil }
        }
        .onChange(of: plan) { moved = nil }
        .onChange(of: focus) { moved = nil }
    }

    // MARK: Where the drawing is

    /// The fit, or the space asked for: where the drawing starts for a view of this `size`.
    private func start(_ size: CGSize) -> (fit: FloorViewport, opening: FloorViewport) {
        let fit = FloorViewport.fit(bounds: plan.drawnBounds, viewWidth: size.width, viewHeight: size.height, padding: padding)
        let box = focus.flatMap { code in plan.placed.first { $0.code == code }?.box }
        return (fit, box.map { fit.focused(on: $0, viewWidth: size.width, viewHeight: size.height) } ?? fit)
    }

    /// Where the drawing is, fingers included.
    private func current(_ size: CGSize) -> FloorViewport {
        kept((moved ?? start(size).opening).composed(panX: dragging.width, panY: dragging.height, pinch: pinching), size)
    }

    /// Whatever the fingers did, the middle of the view stays over the floor.
    private func kept(_ view: FloorViewport, _ size: CGSize) -> FloorViewport {
        view.kept(plan.drawnBounds, viewWidth: size.width, viewHeight: size.height)
    }

    // MARK: The view

    private func content(_ size: CGSize) -> some View {
        let palette = FloorPalette(style, dark: scheme == .dark)
        let view = current(size)
        return ZStack(alignment: .bottomTrailing) {
            Canvas { context, canvasSize in
                var context = context
                FloorPainter.draw(
                    plan, style: style, palette: palette, view: view, size: canvasSize, selected: selected,
                    textScale: min(textScale, 1.6), in: &context
                )
            }
            .contentShape(Rectangle())
            .gesture(move(size).simultaneously(with: pinch(size)))
            .gesture(
                SpatialTapGesture(count: 2).onEnded { tap in
                    moved = kept(current(size).doubleTapped(x: tap.location.x, y: tap.location.y, fit: start(size).fit), size)
                }
                .exclusively(before: SpatialTapGesture(count: 1).onEnded { tap in
                    let now = current(size)
                    onSelect(plan.spaceAt(x: now.drawingX(tap.location.x), y: now.drawingY(tap.location.y)))
                })
            )
            // The drawing is read through the Lista, and what is selected through its card: the
            // canvas is one picture for VoiceOver, with the zoom as its buttons.
            .accessibilityElement()
            .accessibilityLabel("Plano de \(plan.name)")
            .accessibilityHint("Amplía o reduce con los botones. La lista tiene todos los espacios.")

            VStack(spacing: 8) {
                ZoomButton(symbol: "plus", label: "Acercar") { zoomAroundCentre(FloorViewport.buttonZoom, size) }
                ZoomButton(symbol: "minus", label: "Alejar") { zoomAroundCentre(1 / FloorViewport.buttonZoom, size) }
            }
            .padding(12)
            .padding(.bottom, bottomInset)
        }
    }

    // MARK: Gestures

    /// Each gesture settles on its own when it ends, through `FloorViewport`'s pure functions, so
    /// the drawing stays where it was seen whichever of the two ends first.
    private func move(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .updating($dragging) { drag, state, _ in state = drag.translation }
            .onEnded { drag in
                let base = moved ?? start(size).opening
                let settled = base.afterPan(dx: drag.translation.width, dy: drag.translation.height, whilePinching: pinching)
                // With a pinch still going the middle-of-view limit waits for it: it is applied when that ends.
                moved = pinching == nil ? kept(settled, size) : settled
            }
    }

    private func pinch(_ size: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($pinching) { pinch, state, _ in
                state = FloorViewport.Pinch(magnification: pinch.magnification, pivotX: pinch.startAnchor.x * size.width, pivotY: pinch.startAnchor.y * size.height)
            }
            .onEnded { pinch in
                let ended = FloorViewport.Pinch(magnification: pinch.magnification, pivotX: pinch.startAnchor.x * size.width, pivotY: pinch.startAnchor.y * size.height)
                moved = kept((moved ?? start(size).opening).afterPinch(ended), size)
            }
    }

    private func zoomAroundCentre(_ factor: Double, _ size: CGSize) {
        moved = kept(current(size).zoomed(factor, pivotX: size.width / 2, pivotY: size.height / 2), size)
    }
}

/// + and -, for whoever cannot pinch: 44 points, like every other target.
private struct ZoomButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                // The glyph keeps its size: the button is 44 points whatever the text size, and a
                // larger glyph would spill out of it.
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().stroke(.separator))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
