import SwiftUI

/// "Personalizar la barra": the icons shake and are dragged along the bar, as on the Home Screen.
///
/// Dragging is not the only way: a tap picks an icon and two buttons move it, and VoiceOver has the same moves as
/// actions. With "Reducir movimiento" nothing shakes; a dashed outline says what can be moved.
struct BarEditor: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let layout: BarLayout
    let onChange: (BarLayout) -> Void
    let onDone: () -> Void

    @State private var picked: KAppDestination?
    @State private var dragged: KAppDestination?
    @State private var dragX: CGFloat = 0
    /// False again also when the system cancels the drag, so no icon stays lifted.
    @GestureState private var holding = false

    private static let space = "bar-editor"

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture(perform: onDone)
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                tray
                bar
            }
            .padding(.horizontal, KMetrics.tabBarInset)
            .padding(.bottom, KMetrics.tabBarBottom)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onDone)
    }

    private var tray: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Personalizar la barra").font(KType.subject).foregroundStyle(KColor.text)
                .accessibilityAddTraits(.isHeader)
            Text("Arrastra los iconos para ordenarlos, o toca uno y muévelo con los botones.")
                .font(KType.meta).foregroundStyle(KColor.textSoft)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                chip("← Izquierda", enabled: pickedIndex.map { $0 > 0 } ?? false) { move(-1) }
                chip("Derecha →", enabled: pickedIndex.map { $0 < layout.tabs.count - 1 } ?? false) { move(1) }
            }
            ForEach(layout.removed) { tab in
                chip("Agregar \(tab.title)", enabled: true) { change { $0.add(tab) } }
            }
            HStack(spacing: 8) {
                Button(action: onDone) {
                    Text("Listo").font(KType.rowTitle).foregroundStyle(KColor.onAction)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(KColor.actionFill, in: Capsule())
                }
                .buttonStyle(.plain)
                chip("Restablecer", enabled: !layout.isDefault) { change { $0.reset() } }
            }
        }
        .padding(KMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(elevated: true)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func chip(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(KType.link).foregroundStyle(KColor.text)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(Capsule().strokeBorder(KColor.border, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }

    private var bar: some View {
        GeometryReader { proxy in
            let slot = proxy.size.width / CGFloat(max(layout.tabs.count, 1))
            HStack(spacing: 0) {
                ForEach(Array(layout.tabs.enumerated()), id: \.element) { index, tab in
                    cell(tab, index: index, width: slot)
                        .offset(x: dragged == tab ? dragX - slot * (CGFloat(index) + 0.5) : 0, y: dragged == tab ? -10 : 0)
                        .zIndex(dragged == tab ? 1 : 0)
                        .gesture(
                            DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
                                .updating($holding) { _, held, _ in held = true }
                                .onChanged { value in
                                    dragged = tab
                                    picked = tab
                                    dragX = value.location.x
                                    let target = Int(value.location.x / slot)
                                    withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) {
                                        change { $0.move(tab, to: target) }
                                    }
                                }
                        )
                }
            }
            .coordinateSpace(name: Self.space)
        }
        .frame(height: 76)
        .background(KColor.surface, in: RoundedRectangle(cornerRadius: 30))
        .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(KColor.glassLine, lineWidth: 1))
        .dynamicTypeSize(...DynamicTypeSize.large)
        .onChange(of: holding) { _, held in
            if !held { withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { dragged = nil } }
        }
    }

    private func cell(_ tab: KAppDestination, index: Int, width: CGFloat) -> some View {
        let isPicked = picked == tab
        return VStack(spacing: 3) {
            tab.icon.frame(width: 25, height: 25)
            Text(tab.title).font(KFont.fixed(11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(isPicked ? KColor.action : KColor.text)
        .frame(width: width, height: 64)
        .background(isPicked ? KColor.action.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            if reduceMotion {
                RoundedRectangle(cornerRadius: 18).strokeBorder(KColor.action, style: StrokeStyle(lineWidth: 1.5, dash: [4]))
                    .padding(2)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { picked = tab }
        // Every other icon leans the other way, as on the Home Screen.
        .phaseAnimator([1.0, -1.0]) { view, lean in
            view.rotationEffect(.degrees(reduceMotion || dragged == tab ? 0 : lean * (index.isMultiple(of: 2) ? 2.2 : -2.2)))
        } animation: { _ in .easeInOut(duration: 0.14) }
        .scaleEffect(dragged == tab ? 1.12 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction { picked = tab }
        .accessibilityAction(named: "Mover a la izquierda") { change { $0.move(tab, to: index - 1) } }
        .accessibilityAction(named: "Mover a la derecha") { change { $0.move(tab, to: index + 1) } }
        .overlay(alignment: .topTrailing) {
            if layout.canRemove(tab) {
                Button { change { $0.remove(tab) } } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(KColor.surface, KColor.text)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: 6, y: -20)
                .accessibilityLabel("Quitar \(tab.title)")
            }
        }
    }

    private var pickedIndex: Int? { picked.flatMap { layout.tabs.firstIndex(of: $0) } }

    private func move(_ step: Int) {
        guard let picked, let index = pickedIndex else { return }
        withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { change { $0.move(picked, to: index + step) } }
    }

    private func change(_ edit: (inout BarLayout) -> Void) {
        var next = layout
        edit(&next)
        if next != layout { onChange(next) }
    }
}
