import Foundation

/// One line of the canvas: `to` asks for `from`.
struct CanvasLink: Equatable {
    let from: String
    let to: String
}

/// Where the rows of the canvas fall. `rows` gives each course its row, which may be fractional: a
/// half row of air separates the bands. `height` is the number of rows including that air.
struct LaneLayout: Equatable {
    let rows: [String: Double]
    let height: Double
}

/// Rows are chains (#311). A course follows its prerequisite on the same row, so a chain reads as
/// one line. Order of the bands: chains and single courses, then the elective slots, then the
/// pensum's last knowledge area on its own, the formation courses every pensum prints apart.
/// Deterministic: the same pensum always gives the same rows.
///
/// Columns come from the pensum's own `level`, never from a plan, so they do not move.
func layoutLanes(_ pensum: Pensum) -> LaneLayout {
    let graph = PrerequisiteGraph(courses: pensum.courses)
    var position: [String: Int] = [:]
    var byCode: [String: PensumCourse] = [:]
    for (index, course) in pensum.courses.enumerated() {
        if position[course.pensumItemCode] == nil { position[course.pensumItemCode] = index }
        byCode[course.pensumItemCode] = course
    }

    // A chain starts at each course not yet seen and follows its first direct dependent, in the
    // pensum's order, that is unseen and at a higher level.
    var seen = Set<String>()
    var chains: [[PensumCourse]] = []
    for start in pensum.courses {
        guard seen.insert(start.pensumItemCode).inserted else { continue }
        var chain = [start]
        while let last = chain.last {
            let next = graph.opensDirectly(last.pensumItemCode)
                .compactMap { byCode[$0] }
                .sorted { (position[$0.pensumItemCode] ?? 0) < (position[$1.pensumItemCode] ?? 0) }
                .first { !seen.contains($0.pensumItemCode) && $0.level > last.level }
            guard let next else { break }
            seen.insert(next.pensumItemCode)
            chain.append(next)
        }
        chains.append(chain)
    }

    let bandArea = pensum.areas.last?.code
    let bands: [([PensumCourse]) -> Bool] = [
        { $0[0].area != bandArea && !$0[0].isElectiveSlot },
        { $0[0].isElectiveSlot },
        { $0[0].area == bandArea && !$0[0].isElectiveSlot },
    ]
    var rows: [String: Double] = [:]
    var base = 0.0
    for inBand in bands {
        var lanes: [[ClosedRange<Int>]] = []
        for chain in chains.filter(inBand) {
            let span = chain[0].level...chain[chain.count - 1].level
            let lane = lanes.firstIndex { $0.allSatisfy { !$0.overlaps(span) } } ?? lanes.count
            if lane == lanes.count { lanes.append([]) }
            lanes[lane].append(span)
            for course in chain { rows[course.pensumItemCode] = base + Double(lane) }
        }
        if !lanes.isEmpty { base += Double(lanes.count) + 0.5 }
    }
    return LaneLayout(rows: rows, height: base)
}

/// Every line of the canvas, one per prerequisite that is in the pensum, in the pensum's order.
func canvasLinks(_ pensum: Pensum) -> [CanvasLink] {
    let graph = PrerequisiteGraph(courses: pensum.courses)
    return pensum.courses.flatMap { course in
        graph.requires(course.pensumItemCode).map { CanvasLink(from: $0, to: course.pensumItemCode) }
    }
}

/// A point of the canvas, in the layout's own units (points at zoom 1).
struct CanvasPoint: Equatable {
    let x: Double
    let y: Double
}

/// The measures of the canvas at zoom 1, in points. The prototype's: a box 148 x 58.
struct CanvasGeometry {
    var boxWidth = 148.0
    var boxHeight = 58.0
    var columnStep = 196.0
    var rowStep = 80.0
    var margin = 20.0
    /// How far before the next box the elbow turns, in the gap between columns.
    var elbowBefore = 24.0

    func left(level: Int) -> Double { Double(level - 1) * columnStep + margin }
    func top(row: Double) -> Double { row * rowStep + margin }
    func width(levels: Int) -> Double { Double(levels) * columnStep }
    func height(_ layout: LaneLayout) -> Double { layout.height * rowStep }

    /// The line from the right edge of the source to the left edge of the target: out, down or up
    /// inside the gap before the target's column, then in. Both come as column (level) and row.
    func elbow(fromLevel: Int, fromRow: Double, toLevel: Int, toRow: Double) -> [CanvasPoint] {
        let x1 = left(level: fromLevel) + boxWidth
        let y1 = top(row: fromRow) + boxHeight / 2
        let x2 = left(level: toLevel)
        let y2 = top(row: toRow) + boxHeight / 2
        let turn = x2 - elbowBefore
        return [CanvasPoint(x: x1, y: y1), CanvasPoint(x: turn, y: y1), CanvasPoint(x: turn, y: y2), CanvasPoint(x: x2, y: y2)]
    }
}
