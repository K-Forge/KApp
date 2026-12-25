import Foundation

/// The prerequisite graph of a pensum, for the canvas (#311). Everything is read from the pensum's
/// own `prerequisites`: no course code or name is written in the client. A prerequisite that is not
/// in the pensum is ignored, and a cycle in the data is survived, never looped on. An elective slot
/// is a normal node, named by its `pensumItemCode`.
struct PrerequisiteGraph: Equatable {
    private let before: [String: [String]]
    private let after: [String: [String]]

    init(courses: [PensumCourse]) {
        let codes = Set(courses.map(\.pensumItemCode))
        var before: [String: [String]] = [:]
        var order: [String] = []
        for course in courses {
            let code = course.pensumItemCode
            if before[code] == nil { order.append(code) }
            var seen = Set<String>()
            before[code] = course.prerequisites.filter { codes.contains($0) && $0 != code && seen.insert($0).inserted }
        }
        // Walked in the pensum's order, so what a course opens is listed in the pensum's order.
        var after: [String: [String]] = [:]
        for code in order {
            for required in before[code] ?? [] { after[required, default: []].append(code) }
        }
        self.before = before
        self.after = after
    }

    /// The courses `code` asks for directly.
    func requires(_ code: String) -> [String] { before[code] ?? [] }

    /// The courses that ask for `code` directly.
    func opensDirectly(_ code: String) -> [String] { after[code] ?? [] }

    /// Everything that must come before `code`, each once, never `code` itself.
    func upstream(_ code: String) -> Set<String> { reach(code, before) }

    /// Everything `code` leads to, each once, never `code` itself.
    func downstream(_ code: String) -> Set<String> { reach(code, after) }

    /// "Abre N materias": how many courses come after `code`, counting each once.
    func opens(_ code: String) -> Int { downstream(code).count }

    /// The chain to light up when `code` is tapped: itself, what it needs and what it opens.
    func chain(_ code: String) -> Set<String> { upstream(code).union(downstream(code)).union([code]) }

    /// Breadth first with a `seen` set, never recursion: a cycle ends, and a long chain cannot
    /// overflow the stack.
    private func reach(_ start: String, _ edges: [String: [String]]) -> Set<String> {
        var seen = Set<String>()
        var pending = edges[start] ?? []
        var head = 0
        while head < pending.count {
            let next = pending[head]
            head += 1
            if next != start, seen.insert(next).inserted { pending.append(contentsOf: edges[next] ?? []) }
        }
        return seen
    }
}
