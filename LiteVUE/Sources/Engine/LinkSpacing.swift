import CoreGraphics
import Foundation

/// Where a line is moved to at its two units, so that arrows keep a distance. Nil = where it arrives by itself.
/// Only for showing the map; never saved.
public struct LinkEnds: Equatable, Sendable {
    public var start: CGPoint?
    public var end: CGPoint?
    public init(start: CGPoint? = nil, end: CGPoint? = nil) { self.start = start; self.end = end }
}

/// Arrows at one unit keep a distance (requirements/SPECIAL_LINK_DESIGN.md, 3.3): ends that would lie closer than
/// `gap` slide apart along the outline, as little as possible and in the order in which they arrive.
/// Loops and curves shaped by hand stay where they are; the others give way to them.
enum LinkSpacing {
    static let gap: CGFloat = 13

    /// `units`: only the ends at these units are placed again; nil = all of them.
    static func keepingDistance(_ lines: [RenderableLink], at units: Set<UUID>? = nil, in document: DocumentModel) -> [RenderableLink] {
        struct End { let line: Int, isStart: Bool, point: CGPoint, isFixed: Bool }
        var result = lines, ends: [UUID: [End]] = [:]
        func wanted(_ id: UUID) -> Bool { units?.contains(id) ?? true }
        for (i, line) in lines.enumerated() where wanted(line.sourceID) || wanted(line.targetID) {
            guard let source = document.nodes[line.sourceID], let target = document.nodes[line.targetID] else { continue }
            let natural = LinkGeometry(link: line.link, source: source, target: target)
            let isFixed = natural.isLoop || !line.link.usesAutomaticCurvature
            if wanted(line.sourceID) {
                result[i].ends.start = nil
                ends[line.sourceID, default: []].append(End(line: i, isStart: true, point: natural.start, isFixed: isFixed))
            }
            if wanted(line.targetID) {
                result[i].ends.end = nil
                ends[line.targetID, default: []].append(End(line: i, isStart: false, point: natural.end, isFixed: isFixed))
            }
        }
        for (id, all) in ends where all.count > 1 && all.contains(where: { !$0.isFixed }) {
            guard let node = document.nodes[id], areClose(all.map(\.point), around: node.center) else { continue }
            let outline = Outline(node)
            guard outline.length > 1 else { continue }
            let places = spread(all.map { outline.position(of: $0.point) }, fixed: all.map(\.isFixed), length: outline.length)
            for (k, end) in all.enumerated() where !end.isFixed && abs(places[k].moved) > 0.01 {
                let point = outline.point(at: places[k].place)
                if end.isStart { result[end.line].ends.start = point } else { result[end.line].ends.end = point }
            }
        }
        return result
    }

    private static func areClose(_ points: [CGPoint], around center: CGPoint) -> Bool {
        let turn = points.map { (atan2($0.y - center.y, $0.x - center.x), $0) }.sorted { $0.0 < $1.0 }
        return turn.indices.contains { turn[$0].1.distance(to: turn[($0 + 1) % turn.count].1) < gap }
    }

    /// Places on a closed outline at least `gap` apart, with the smallest total move that keeps their order.
    static func spread(_ natural: [CGFloat], fixed: [Bool], length: CGFloat) -> [(place: CGFloat, moved: CGFloat)] {
        let n = natural.count, gap = min(gap, length / CGFloat(n + 1))
        var order = natural.indices.sorted { (natural[$0], $0) < (natural[$1], $1) }
        // Open the outline where the most room is
        let widest = order.indices.max { a, b in
            func room(_ i: Int) -> CGFloat { natural[order[i]] - natural[order[(i + n - 1) % n]] + (i == 0 ? length : 0) }
            return room(a) < room(b)
        }!
        order = Array(order[widest...] + order[..<widest])
        let first = natural[order[0]]
        // Neighbours that are too close form one block around their common middle
        struct Block { var sum: CGFloat, weight: CGFloat, count: Int; var middle: CGFloat { sum / weight } }
        var blocks: [Block] = [], along: [CGFloat] = []
        for (k, i) in order.enumerated() {
            let place = natural[i] - first + (natural[i] < first ? length : 0)
            along.append(place)
            let weight: CGFloat = fixed[i] ? 1e6 : 1
            blocks.append(Block(sum: (place - CGFloat(k) * gap) * weight, weight: weight, count: 1))
            while blocks.count > 1, blocks[blocks.count - 2].middle > blocks[blocks.count - 1].middle {
                let last = blocks.removeLast()
                blocks[blocks.count - 1].sum += last.sum
                blocks[blocks.count - 1].weight += last.weight
                blocks[blocks.count - 1].count += last.count
            }
        }
        var places = blocks.flatMap { Array(repeating: $0.middle, count: $0.count) }.enumerated().map { $1 + CGFloat($0) * gap }
        if places[n - 1] - places[0] > length - gap { // full all round: evenly
            places = places.indices.map { places[0] + CGFloat($0) * length / CGFloat(n) }
        }
        var result = Array(repeating: (place: CGFloat(0), moved: CGFloat(0)), count: n)
        for (k, i) in order.enumerated() { result[i] = (places[k] + first, places[k] - along[k]) }
        return result
    }

    /// The outline a unit is drawn with, as a closed path that can be measured.
    private struct Outline {
        let node: NodeModel
        var points: [CGPoint] = [], run: [CGFloat] = [0]
        var length: CGFloat { run[run.count - 1] }

        init(_ node: NodeModel) {
            self.node = node
            let r = node.effectiveRect
            let corners = [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
            for i in 0..<4 {
                for step in 0..<16 { points.append(GeometryMath.linkAnchor(for: node, toward: corners[i].lerp(to: corners[(i + 1) % 4], t: CGFloat(step) / 16))) }
            }
            points.append(points[0])
            for i in 1..<points.count { run.append(run[i - 1] + points[i].distance(to: points[i - 1])) }
        }

        func position(of point: CGPoint) -> CGFloat {
            var best: CGFloat = 0, lowest = CGFloat.infinity
            for i in 1..<points.count {
                let side = points[i] - points[i - 1], size = max(side.x * side.x + side.y * side.y, 1e-9), from = point - points[i - 1]
                let t = min(max((from.x * side.x + from.y * side.y) / size, 0), 1)
                let away = point.distance(to: points[i - 1] + side * t)
                if away < lowest { (lowest, best) = (away, run[i - 1] + (run[i] - run[i - 1]) * t) }
            }
            return best
        }

        func point(at place: CGFloat) -> CGPoint {
            let s = (place.truncatingRemainder(dividingBy: length) + length).truncatingRemainder(dividingBy: length)
            let i = min(max(run.firstIndex { $0 >= s } ?? 1, 1), points.count - 1)
            let t = (s - run[i - 1]) / max(run[i] - run[i - 1], 1e-9)
            return GeometryMath.linkAnchor(for: node, toward: points[i - 1].lerp(to: points[i], t: t))
        }
    }
}
