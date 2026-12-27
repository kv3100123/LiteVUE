import CoreGraphics
import Foundation

/// Parts of the width of the visible line, so that thick lines keep their weight.
enum HiddenLineStyle {
    static let width: CGFloat = 0.8, dotWidth: CGFloat = 0.55, dash: CGFloat = 3, opacity: CGFloat = 0.3
    static let colorOnDark = "#CBD5E1"
}

/// A part of a curve, from 0 to 1, that runs under a unit.
public struct HiddenPart: Equatable, Sendable {
    public var range: ClosedRange<CGFloat>
    /// The unit is dark, so the line is drawn light there
    public var isOnDark: Bool
}

/// Where units lie over a line (requirements/SPECIAL_LINK_DESIGN.md, 3.8). There the line shows through: the same
/// curve, thinner and half-transparent, with dots on it. Canvas, presentation and export draw it above the units.
enum HiddenLines {
    static let steps = 48

    /// `lines` with their hidden parts. `units`: what is drawn above the lines (plain units and closed boxes).
    /// `changed`: only lines that end at or meet one of these are looked at again; nil = all of them.
    static func marking(_ lines: [RenderableLink], under units: [NodeModel], changed: Set<UUID>? = nil, in document: DocumentModel) -> [RenderableLink] {
        let rects = units.map { (id: $0.id, node: $0, rect: $0.effectiveRect) }
        let moved = changed.map { ids in rects.filter { ids.contains($0.id) }.map(\.rect) }
        var result = lines
        for i in lines.indices {
            let line = lines[i]
            guard let source = document.nodes[line.sourceID], let target = document.nodes[line.targetID] else { continue }
            let curve = LinkGeometry(line, source: source, target: target).bezier, bounds = curve.controlBounds
            if let changed, let moved, line.hidden.isEmpty, !changed.contains(line.sourceID), !changed.contains(line.targetID),
               !moved.contains(where: { $0.intersects(bounds) }) { continue }
            var parts: [HiddenPart] = []
            for unit in rects where unit.id != line.sourceID && unit.id != line.targetID && unit.rect.intersects(bounds) {
                let ranges = self.ranges(of: curve, under: unit.node)
                guard !ranges.isEmpty else { continue }
                let isOnDark = !LookTable.isLight(unit.node.fillColorHex)
                parts += ranges.map { HiddenPart(range: $0, isOnDark: isOnDark) }
            }
            result[i].hidden = joined(parts.filter(\.isOnDark)) + joined(parts.filter { !$0.isOnDark })
        }
        return result
    }

    /// For a whole map, as the export draws it.
    static func visibleLinks(in document: DocumentModel) -> [RenderableLink] {
        let units = document.nodeOrder.compactMap { document.nodes[$0] }
            .filter { (!$0.isContainer || $0.isCollapsed) && !ContainmentEngine.isHidden(nodeID: $0.id, in: document) }
        return marking(ContainmentEngine.visibleLinks(in: document), under: units, in: document)
    }

    private static func ranges(of curve: CubicBezier, under node: NodeModel) -> [ClosedRange<CGFloat>] {
        func covers(_ t: CGFloat) -> Bool { GeometryMath.contains(point: curve.point(at: t), in: node) }
        /// The edge of the unit between a visible and a hidden point
        func edge(_ visible: CGFloat, _ hidden: CGFloat) -> CGFloat {
            var a = visible, b = hidden
            for _ in 0..<10 { let m = (a + b) / 2; if covers(m) { b = m } else { a = m } }
            return b
        }
        var parts: [ClosedRange<CGFloat>] = [], start: CGFloat?
        for k in 0...steps {
            let t = CGFloat(k) / CGFloat(steps), last = CGFloat(k - 1) / CGFloat(steps)
            if covers(t) {
                if start == nil { start = k == 0 ? 0 : edge(last, t) }
            } else if let from = start {
                parts.append(from...max(from, edge(t, last)))
                start = nil
            }
        }
        if let from = start { parts.append(from...1) }
        return parts
    }

    private static func joined(_ parts: [HiddenPart]) -> [HiddenPart] {
        parts.sorted { $0.range.lowerBound < $1.range.lowerBound }.reduce(into: []) { result, part in
            if let last = result.last?.range, part.range.lowerBound <= last.upperBound {
                result[result.count - 1].range = last.lowerBound...max(last.upperBound, part.range.upperBound)
            } else { result.append(part) }
        }
    }
}

extension CubicBezier {
    /// A box around the four control points: the curve never leaves it.
    var controlBounds: CGRect {
        let x = min(p0.x, p1.x, p2.x, p3.x), y = min(p0.y, p1.y, p2.y, p3.y)
        return CGRect(x: x, y: y, width: max(p0.x, p1.x, p2.x, p3.x) - x, height: max(p0.y, p1.y, p2.y, p3.y) - y)
    }

    /// Exactly the same curve between two of its points.
    func part(_ range: ClosedRange<CGFloat>) -> CubicBezier {
        func split(_ c: CubicBezier, _ t: CGFloat) -> (CubicBezier, CubicBezier) {
            let a = c.p0.lerp(to: c.p1, t: t), b = c.p1.lerp(to: c.p2, t: t), d = c.p2.lerp(to: c.p3, t: t)
            let e = a.lerp(to: b, t: t), f = b.lerp(to: d, t: t), g = e.lerp(to: f, t: t)
            return (CubicBezier(p0: c.p0, p1: a, p2: e, p3: g), CubicBezier(p0: g, p1: f, p2: d, p3: c.p3))
        }
        let first = split(self, range.upperBound).0
        return range.upperBound > 0 ? split(first, range.lowerBound / range.upperBound).1 : first
    }
}
