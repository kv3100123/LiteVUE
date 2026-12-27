import Foundation

/// How much one opened box asks a reader to keep in mind. `LayoutEngine.makeOverview` uses it to decide which boxes
/// open with the boxes inside them still closed.
enum Readability {
    /// What one look can hold.
    static let comfortable = 15

    /// The units in a box, with every box in it open, plus every link beyond those needed to connect them: a chain of
    /// ten is easy, ten units all tied together are not. Text notes are read last and do not count.
    static func load(of box: UUID, in document: DocumentModel) -> Int {
        let inside = ContainmentEngine.allDescendantIDs(of: box, in: document)
        var group: [UUID: UUID] = [:]
        for id in inside where document.nodes[id]?.isTextNote == false { group[id] = id }
        let units = group.count
        func root(_ id: UUID) -> UUID { var id = id; while let up = group[id], up != id { id = up }; return id }
        var pairs: Set<Set<UUID>> = [], extra = 0
        for link in document.links.values {
            let (a, b) = (link.sourceNodeID, link.targetNodeID)
            guard group[a] != nil, group[b] != nil, a != b, pairs.insert([a, b]).inserted else { continue }
            let (x, y) = (root(a), root(b))
            if x == y { extra += 1 } else { group[x] = y }
        }
        return units + extra
    }

    // MARK: - Around a selected unit

    static let nearby: CGFloat = 70
    static let crowd = 14

    /// How busy it is around each of these units, from 0 (calm) to 1 (crowded): the other visible units and lines
    /// within `nearby` of it. What a box holds does not count for that box.
    static func crowding(around ids: Set<UUID>, units: [NodeModel], lines: [RenderableLink], in document: DocumentModel) -> [UUID: CGFloat] {
        guard !ids.isEmpty else { return [:] }
        let paths: [(line: RenderableLink, points: [CGPoint])] = lines.compactMap { line in
            guard let source = document.nodes[line.sourceID], let target = document.nodes[line.targetID] else { return nil }
            let curve = LinkGeometry(line, source: source, target: target).bezier
            return (line, (0...8).map { curve.point(at: CGFloat($0) / 8) })
        }
        var result: [UUID: CGFloat] = [:]
        for id in ids {
            guard let node = document.nodes[id] else { continue }
            let area = node.effectiveRect.insetBy(dx: -nearby, dy: -nearby)
            let own = node.isContainer && !node.isCollapsed ? ContainmentEngine.allDescendantIDs(of: id, in: document) : []
            var count = units.reduce(0) { $0 + ($1.id != id && !own.contains($1.id) && $1.effectiveRect.intersects(area) ? 1 : 0) }
            for path in paths where count < crowd && !(own.contains(path.line.sourceID) && own.contains(path.line.targetID)) {
                if path.points.contains(where: area.contains) { count += 1 }
            }
            result[id] = min(1, CGFloat(count) / CGFloat(crowd))
        }
        return result
    }
}
