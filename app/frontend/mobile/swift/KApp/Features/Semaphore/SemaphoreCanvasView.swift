import SwiftUI

/// The semáforo as a canvas (#311): the whole pensum laid out once, in points at zoom 1, and moved
/// and zoomed as one layer, so nothing is measured again on a frame. The semester headings are not
/// part of it: they stay at the top while the canvas moves under them, each over its own column.
/// Lines are only the pensum's prerequisites, one kind, continuous. Drag to move, pinch to zoom,
/// double tap to go in and, close enough, back to the whole of it.
struct SemaphoreCanvasView: View {
    let data: SemaphoreData
    let colouring: CanvasColouring
    /// What the floating tab bar takes at the bottom.
    let bottomInset: CGFloat
    @Binding var memory: CanvasMemory?
    /// The light that is on in the header: only its courses stand out.
    var light: SemaphoreLight?
    /// The person moved or zoomed the canvas. Told when the finger lifts, so its size never changes under it.
    var onMove: () -> Void = {}
    /// The course tapped, if any: its chain is lit and its card is open.
    let selected: String?
    let onSelect: (String?) -> Void
    var canChoose = false
    var model: SemaphoreModel?
    var onElective: (String) -> Void = { _ in }
    /// Lines a plan left in the wrong order: drawn solid, red and thicker, with a mark on them.
    var warnings: [CanvasLink] = []

    private let geometry = CanvasGeometry()
    private let headingHeight: CGFloat = 56
    /// What the card takes at the bottom, so a tapped course is never left under it.
    private let cardReserve: CGFloat = 170
    /// A box smaller than this on screen is still this big to a finger.
    private let minTouch: Double = 44

    @State private var viewport = CanvasViewport(zoom: 1, offsetX: 0, offsetY: 0)
    @State private var placedIn: CanvasViewport.Frame?
    @State private var tracker = FlingTracker()
    @State private var taps = TapAfterFling()
    @State private var lastTranslation = CGSize.zero
    @State private var lastMagnification = 1.0
    @State private var pinching = false
    @State private var fling: Task<Void, Never>?
    @Environment(\.colorScheme) private var scheme

    private var contentWidth: Double { geometry.width(levels: data.pensum.levels) }
    private var contentHeight: Double { geometry.height(data.layout) }

    private func makeFrame(_ size: CGSize) -> CanvasViewport.Frame {
        CanvasViewport.Frame(
            viewWidth: size.width, viewHeight: size.height,
            contentWidth: contentWidth, contentHeight: contentHeight, density: 1,
            topInset: headingHeight + 8, bottomInset: bottomInset + 56
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let frame = makeFrame(proxy.size)
            ZStack(alignment: .topLeading) {
                // The canvas is far larger than the view; what the stack measures is the view.
                canvas.frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .gesture(drag(frame).simultaneously(with: magnify(frame)))
                    // A finger that only rests on the canvas stops a fling too, without moving 4 points.
                    // If one was going, that touch only stops it: its tap does not select (`TapAfterFling`).
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { _ in taps.fingerDown(flingActive: fling != nil); stopFling() }
                            .onEnded { _ in taps.fingerUp() }
                    )
                    // A double tap zooms, so a single tap waits to be sure it is not the first of two. These are
                    // simultaneous: next to the zero-distance drag above, a plain `.gesture` never saw a tap (the
                    // drag takes the touch), so no course could be selected or painted.
                    .simultaneousGesture(
                        SpatialTapGesture(count: 2).onEnded { tap in
                            stopFling()
                            viewport = viewport.doubleTapped(frame, x: tap.location.x, y: tap.location.y)
                        }
                        .exclusively(before: SpatialTapGesture(count: 1).onEnded { tap in
                            stopFling()
                            guard taps.tapSelects() else { return }
                            let box = viewport.boxAt(frame, boxes: data.boxes, x: tap.location.x, y: tap.location.y, minTouch: minTouch)
                            onSelect(box?.code)
                        })
                    )
                Headings(data: data, geometry: geometry, viewport: viewport, frame: frame, far: viewport.isFar)
                    .frame(height: headingHeight + 16)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                VStack(alignment: .trailing, spacing: 8) {
                    ZoomBar(
                        onIn: { stopFling(); viewport = viewport.zoomed(frame, factor: CanvasViewport.buttonZoom, px: frame.viewWidth / 2, py: frame.viewHeight / 2) },
                        onOut: { stopFling(); viewport = viewport.zoomed(frame, factor: 1 / CanvasViewport.buttonZoom, px: frame.viewWidth / 2, py: frame.viewHeight / 2) },
                        onAll: { stopFling(); viewport = viewport.isOverview(frame) ? opening(frame) : CanvasViewport.fitAll(frame) }
                    )
                    if let selected, let item = data.item(selected) {
                        // The card absorbs taps and drags: they must not reach the canvas under it.
                        ChainCardView(data: data, item: item, canChoose: canChoose, model: model, onElective: onElective) { onSelect(nil) }
                            .contentShape(Rectangle())
                            .onTapGesture {}
                            .gesture(DragGesture(minimumDistance: 0))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.horizontal, 12)
                .padding(.bottom, bottomInset + 8)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
            .onChange(of: proxy.size, initial: true) { place(makeFrame(proxy.size)) }
            .onChange(of: selected) { _, code in reveal(code, makeFrame(proxy.size)) }
            .onDisappear {
                stopFling()
                if let placedIn { memory = viewport.memory(placedIn) }
            }
        }
    }

    // MARK: The canvas

    private var canvas: some View {
        let itemOf = Dictionary(data.items.map { ($0.course.pensumItemCode, $0) }, uniquingKeysWith: { first, _ in first })
        let semesters = data.semesters
        let hot = selected.map { data.chain($0) }
        return ZStack(alignment: .topLeading) {
            Links(data: data, geometry: geometry, dark: scheme == .dark, hot: hot, warned: Set(warnings))
            ForEach(data.boxes, id: \.code) { box in
                if let item = itemOf[box.code] {
                    CourseBoxView(
                        item: item, semester: semesters[box.code], colouring: colouring,
                        far: viewport.isFar, size: CGSize(width: box.width, height: box.height),
                        // A tapped course's chain goes first; without one, the light of the header.
                        dim: hot.map { !$0.contains(box.code) } ?? light.map { $0 != SemaphoreLight(item.status) } ?? false, selected: selected == box.code,
                        spoken: data.electiveSpeech(item), onSelect: { onSelect(box.code) }
                    )
                    .offset(x: box.left, y: box.top)
                }
            }
        }
        .frame(width: contentWidth, height: contentHeight, alignment: .topLeading)
        .scaleEffect(viewport.zoom, anchor: .topLeading)
        .offset(x: viewport.offsetX, y: viewport.offsetY)
    }

    // MARK: Where it opens

    /// On the student's own semester, at a size where names read, under the headings.
    private func opening(_ frame: CanvasViewport.Frame) -> CanvasViewport {
        let level = min(max(data.period.current, 1), data.pensum.levels)
        return CanvasViewport.opening(frame, columnLeft: geometry.left(level: level), columnWidth: geometry.boxWidth)
    }

    /// The first size, or a new one (the phone turned): the point that was at the centre stays there.
    private func place(_ new: CanvasViewport.Frame) {
        guard new.viewWidth > 0, new.viewHeight > 0 else { return }
        if let old = placedIn, old.viewWidth > 0 {
            viewport = CanvasViewport.restore(new, memory: viewport.memory(old))
        } else if let memory {
            viewport = CanvasViewport.restore(new, memory: memory)
        } else {
            viewport = opening(new)
        }
        placedIn = new
    }

    /// A tapped course must not end up under its own card: it is brought into what is left free,
    /// with a short glide. One already in plain sight is left where it is.
    private func reveal(_ code: String?, _ frame: CanvasViewport.Frame) {
        guard let code, let box = data.boxes.first(where: { $0.code == code }) else { return }
        let from = viewport
        let to = from.revealed(frame, box: box, bottomReserve: frame.bottomInset + cardReserve)
        guard to != from else { return }
        stopFling()
        fling = Task { @MainActor in
            for step in 1...12 {
                try? await Task.sleep(for: .milliseconds(16))
                if Task.isCancelled { return }
                let t = Double(step) / 12
                let eased = t * t * (3 - 2 * t)
                viewport = CanvasViewport(
                    zoom: from.zoom,
                    offsetX: from.offsetX + (to.offsetX - from.offsetX) * eased,
                    offsetY: from.offsetY + (to.offsetY - from.offsetY) * eased
                )
            }
            if !Task.isCancelled { fling = nil }
        }
    }

    // MARK: Gestures

    private func milliseconds(_ date: Date) -> Int { Int(date.timeIntervalSinceReferenceDate * 1000) }

    private func drag(_ frame: CanvasViewport.Frame) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                stopFling()
                viewport = viewport.panned(
                    frame, dx: value.translation.width - lastTranslation.width,
                    dy: value.translation.height - lastTranslation.height
                )
                lastTranslation = value.translation
                // A pinch is fed as two fingers, so a pinch letting go does not throw the canvas.
                let at: (x: Double, y: Double) = (Double(value.location.x), Double(value.location.y))
                tracker.add(timeMs: milliseconds(value.time), positions: pinching ? [at, at] : [at])
            }
            .onEnded { value in
                lastTranslation = .zero
                onMove()
                guard let speed = tracker.finish(timeMs: milliseconds(value.time)), !pinching else { return }
                startFling(speed, frame)
            }
    }

    private func magnify(_ frame: CanvasViewport.Frame) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                stopFling()
                pinching = true
                let factor = value.magnification / lastMagnification
                lastMagnification = value.magnification
                viewport = viewport.zoomed(frame, factor: factor, px: value.startLocation.x, py: value.startLocation.y)
            }
            .onEnded { _ in
                onMove()
                lastMagnification = 1
                pinching = false
            }
    }

    private func stopFling() {
        fling?.cancel()
        fling = nil
    }

    /// The canvas keeps moving at the speed the finger left with, slowing down until it stops or
    /// reaches an edge.
    private func startFling(_ speed: (x: Double, y: Double), _ frame: CanvasViewport.Frame) {
        stopFling()
        fling = Task { @MainActor in
            var vx = speed.x
            var vy = speed.y
            while !Task.isCancelled, hypot(vx, vy) > 30 {
                try? await Task.sleep(for: .milliseconds(16))
                // `sleep` returns at once when the task is cancelled: one more step would still move it.
                if Task.isCancelled { return }
                viewport = viewport.panned(frame, dx: vx * 0.016, dy: vy * 0.016)
                vx *= 0.94
                vy *= 0.94
            }
            // It ran out by itself: nothing is moving any more.
            if !Task.isCancelled { fling = nil }
        }
    }
}

/// One line per prerequisite, from the right edge of the course that is asked for to the left edge
/// of the one that asks, turning in the gap before it. Always continuous and always the same kind.
private struct Links: View {
    let data: SemaphoreData
    let geometry: CanvasGeometry
    let dark: Bool
    /// The tapped course's chain: only the lines inside it stay lit.
    let hot: Set<String>?
    let warned: Set<CanvasLink>

    var body: some View {
        let levels = Dictionary(data.pensum.courses.map { ($0.pensumItemCode, $0.level) }, uniquingKeysWith: { first, _ in first })
        Canvas { context, _ in
            let colour = dark ? Color.white : Color(hex: 0x3B3142)
            func path(of link: CanvasLink) -> (Path, [(x: Double, y: Double)])? {
                guard let from = levels[link.from], let to = levels[link.to],
                      let fromRow = data.layout.rows[link.from], let toRow = data.layout.rows[link.to] else { return nil }
                let points = geometry.elbow(fromLevel: from, fromRow: fromRow, toLevel: to, toRow: toRow)
                var path = Path()
                path.move(to: CGPoint(x: points[0].x, y: points[0].y))
                for point in points.dropFirst() { path.addLine(to: CGPoint(x: point.x, y: point.y)) }
                return (path, points.map { (x: $0.x, y: $0.y) })
            }
            for link in data.links where !warned.contains(link) {
                guard let (path, _) = path(of: link) else { continue }
                let lit = hot.map { $0.contains(link.from) && $0.contains(link.to) } ?? true
                context.stroke(
                    path, with: .color(colour.opacity(lit ? 0.85 : 0.12)),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                )
            }
            // A line left in the wrong order: solid, red and thicker, with a mark on it, so it is
            // told apart by shape as well as colour. Never dashed.
            for link in data.links where warned.contains(link) {
                guard let (path, points) = path(of: link) else { continue }
                context.stroke(path, with: .color(KColor.error), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                let a = points[(points.count - 1) / 2], b = points[points.count / 2]
                warningMark(context, at: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), radius: 11)
            }
        }
        .frame(width: geometry.width(levels: data.pensum.levels), height: geometry.height(data.layout))
        .allowsHitTesting(false)
    }
}

/// A triangle with an exclamation mark, centred on `at`: the mark a line out of order carries.
private func warningMark(_ context: GraphicsContext, at: CGPoint, radius r: Double) {
    var triangle = Path()
    triangle.move(to: CGPoint(x: at.x, y: at.y - r))
    triangle.addLine(to: CGPoint(x: at.x + r * 1.1, y: at.y + r * 0.8))
    triangle.addLine(to: CGPoint(x: at.x - r * 1.1, y: at.y + r * 0.8))
    triangle.closeSubpath()
    context.stroke(triangle, with: .color(.white), style: StrokeStyle(lineWidth: r * 0.5, lineJoin: .round))
    context.fill(triangle, with: .color(KColor.error))
    var stem = Path()
    stem.move(to: CGPoint(x: at.x, y: at.y - r * 0.35))
    stem.addLine(to: CGPoint(x: at.x, y: at.y + r * 0.2))
    context.stroke(stem, with: .color(.white), style: StrokeStyle(lineWidth: r * 0.28, lineCap: .round))
    context.fill(Path(ellipseIn: CGRect(x: at.x - r * 0.15, y: at.y + r * 0.5 - r * 0.15, width: r * 0.3, height: r * 0.3)), with: .color(.white))
}

/// The semesters' names and credits, fixed at the top while the canvas moves under them, each
/// centred over its column wherever the canvas is.
private struct Headings: View {
    let data: SemaphoreData
    let geometry: CanvasGeometry
    let viewport: CanvasViewport
    let frame: CanvasViewport.Frame
    let far: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                stops: [.init(color: KColor.background, location: 0), .init(color: KColor.background, location: 0.7),
                        .init(color: KColor.background.opacity(0), location: 1)],
                startPoint: .top, endPoint: .bottom
            )
            ForEach(1...max(data.pensum.levels, 1), id: \.self) { level in
                let colour = SemesterColors.of(level, dark: scheme == .dark)
                VStack(spacing: 2) {
                    Text(romanSemester(level))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color(rgb: colour.onFill))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 2)
                        .background(Color(rgb: colour.fill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    if !far {
                        Text(SemaphoreStyle.credits(data.credits(level: level)))
                            .font(.system(size: 11))
                            .foregroundStyle(KColor.textSoft)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .position(x: viewport.screenX(frame, geometry.left(level: level) + geometry.boxWidth / 2), y: 8 + 22)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

/// Closer, farther and the whole of it. Buttons are actions, so they are the one place pink is used here.
private struct ZoomBar: View {
    let onIn: () -> Void
    let onOut: () -> Void
    let onAll: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            button("minus", "Alejar", onOut)
            button("plus", "Acercar", onIn)
            button("arrow.up.left.and.arrow.down.right", "Ver todo el semáforo", onAll)
        }
        .background(KColor.surface, in: Capsule())
        .overlay(Capsule().stroke(KColor.border, lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
    }

    private func button(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(KColor.action)
                .frame(width: 48, height: 48)
        }
        .accessibilityLabel(label)
    }
}
