import CoreGraphics
import Foundation

/// Finds the way of a line that a reader can follow best (requirements/SPECIAL_LINK_DESIGN.md, 3.4, 3.5, 3.7):
/// not behind a unit, not over a title, words free, few crossings, no needless detour. Every way is one soft curve
/// with up to two bends (`LinkWay`), stored relative to its two units so that it follows them.
///
/// Ways are tried from the shortest to the longest, and the search stops when no longer one can win. Loops, curves
/// shaped by hand and lines that were not asked for stay as they are; the others keep clear of them.
final class LinkRouter {
    private static let steps = 24
    /// Points 0...steps of a cubic curve as weights of its four control points
    private static let weights: [(CGFloat, CGFloat, CGFloat, CGFloat)] = (0...steps).map {
        let t = CGFloat($0) / CGFloat(steps), u = 1 - t
        return (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
    }
    private static let bends: [CGFloat] = [0, 40, -40, 90, -90, 160, -160, 250, -250, 370, -370, 520, -520]
    /// Plain bows in between
    private static let bows: [CGFloat] = [20, -20, 65, -65, 120, -120, 200, -200, 310, -310, 440, -440]
    private static let reaches: [(CGFloat, CGFloat)] = [(0.33, 0.67), (0, 1), (0, 0.67), (0.33, 1)]
    private static let spots: [CGFloat] = [12, 11, 13, 10, 14, 9, 15, 8, 16, 7, 17, 6, 18, 5, 19].map { $0 / CGFloat(steps) }

    private struct Line {
        let id: UUID, source: NodeModel, target: NodeModel
        var link: LinkModel
        let isFree: Bool
        let words: CGSize?
        /// The two units, what is in them, and the boxes they are in
        let own: Set<UUID>
    }
    /// One way of a line, as a reader sees it
    private struct Drawn {
        var points: [CGPoint] = [], bounds = CGRect.null, length: CGFloat = 0
        var words = CGRect.null, spot: CGFloat = 0.5
    }
    private struct Way { var offset: CGFloat = 0, way: LinkWay?; var drawn: Drawn; var base: CGFloat }
    private struct Price { var total: CGFloat, trouble: CGFloat, drawn: Drawn }

    private var lines: [Line] = [], drawn: [Drawn] = []
    private var units: [(id: UUID, rect: CGRect)] = [], titles: [(id: UUID, rect: CGRect)] = [], boxes: [(id: UUID, rect: CGRect)] = []
    private var area = CGRect.null

    private init(_ document: DocumentModel) {
        for id in document.nodeOrder {
            guard let node = document.nodes[id], !ContainmentEngine.isHidden(nodeID: id, in: document) else { continue }
            let rect = node.effectiveRect
            area = area.union(rect)
            guard node.isContainer && !node.isCollapsed else { units.append((id, rect)); continue }
            boxes.append((id, rect))
            titles.append((id, CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: ContainmentEngine.headerBandHeight(for: node))))
        }
        area = area.insetBy(dx: -170, dy: -50)
        for item in ContainmentEngine.visibleLinks(in: document) {
            guard let source = document.nodes[item.sourceID], let target = document.nodes[item.targetID] else { continue }
            var own: Set<UUID> = [source.id, target.id]
            for id in [source.id, target.id] {
                var up = document.nodes[id]?.parentID
                while let box = up, own.insert(box).inserted { up = document.nodes[box]?.parentID }
            }
            let geometry = LinkGeometry(link: item.link, source: source, target: target)
            let words = item.link.label.isEmpty ? nil : GeometryMath.linkLabelSize(for: item.link.label, fontSize: geometry.labelFontSize)
            lines.append(Line(id: item.id, source: Self.settled(source), target: Self.settled(target), link: item.link,
                              isFree: item.link.usesAutomaticCurvature && !geometry.isLoop, words: words, own: own))
            var shown = Self.draw(geometry.bezier)
            if words != nil { shown.words = geometry.labelRect(for: item.link.label) }
            drawn.append(shown)
        }
    }

    /// A closed box with the size it is drawn at, so that its title is not measured for every way that is tried.
    private static func settled(_ node: NodeModel) -> NodeModel {
        guard node.isContainer && node.isCollapsed else { return node }
        var copy = node
        (copy.width, copy.height, copy.isCollapsed) = (node.effectiveRect.width, node.effectiveRect.height, false)
        return copy
    }

    // MARK: - Entry points

    /// Gives these links the best way, all of them anew. Used after an automatic layout.
    static func route(_ ids: [UUID], in document: inout DocumentModel) {
        let router = LinkRouter(document), wanted = Set(ids)
        let chosen = router.lines.indices.filter { wanted.contains(router.lines[$0].id) && router.lines[$0].isFree }
            .sorted { (router.span($0), $0) < (router.span($1), $1) }
        guard !chosen.isEmpty else { return }
        // Not yet drawn: the first ones do not have to keep clear of the old ways
        for i in chosen { router.drawn[i] = Drawn() }
        let ways = chosen.map(router.ways)
        for pass in 0..<(chosen.count > 150 ? 2 : 3) {
            var changed = false
            for (k, i) in chosen.enumerated() {
                let before = router.lines[i].link
                router.take(router.best(i, among: ways[k])!.way, for: i)
                changed = changed || router.lines[i].link != before
            }
            if pass > 0 && !changed { break }
        }
        router.save(chosen, in: &document)
    }

    /// Gives a new way to those of these links that need one: behind a unit, over a title, or with covered words.
    /// A bow that is not needed any more becomes straight again.
    static func settle(_ ids: Set<UUID>, in document: inout DocumentModel) {
        LinkRouter(document).settle(ids, in: &document)
    }

    private func settle(_ ids: Set<UUID>, in document: inout DocumentModel) {
        var pairs: [Set<UUID>: Int] = [:]
        for line in lines { pairs[[line.source.id, line.target.id], default: 0] += 1 }
        let chosen = lines.indices.filter { ids.contains(lines[$0].id) && lines[$0].isFree }
            .sorted { (span($0), $0) < (span($1), $1) }
        for i in chosen {
            let line = lines[i], isAlone = pairs[[line.source.id, line.target.id]] == 1
            let now = price(i, drawn[i], base: detour(drawn[i], i), below: .infinity, spots: [line.link.labelPosition])
            let straight = straight(i)
            if isAlone, line.link.way != nil || line.link.curvatureOffset != 0 {
                let price = price(i, straight.drawn, base: straight.base, below: .infinity)
                if price.trouble == 0 && price.total < now.total - 0.01 { take((straight, price.drawn), for: i); continue }
            }
            guard now.trouble > 0, let best = best(i, among: ways(i)), best.price < now.total - 1 else { continue }
            take(best.way, for: i)
        }
        save(chosen, in: &document)
    }

    /// After units moved or changed size: lines of a moved unit and lines that are now covered settle, if they need it.
    /// What moved together stays together.
    static func settle(since before: DocumentModel, in document: inout DocumentModel) {
        struct Move: Equatable { var x: CGFloat = 0, y: CGFloat = 0, width: CGFloat = 0, height: CGFloat = 0 }
        var moves: [UUID: Move] = [:]
        for (id, node) in document.nodes {
            guard let old = before.nodes[id]?.effectiveRect else { continue }
            let new = node.effectiveRect
            let move = Move(x: new.minX - old.minX, y: new.minY - old.minY, width: new.width - old.width, height: new.height - old.height)
            if max(abs(move.x), abs(move.y), abs(move.width), abs(move.height)) > 0.01 { moves[id] = move }
        }
        guard !moves.isEmpty else { return }
        func move(_ id: UUID) -> Move { moves[id] ?? Move() }
        let router = LinkRouter(document)
        var ids: Set<UUID> = []
        for (i, line) in router.lines.enumerated() where line.isFree {
            let own = move(line.source.id)
            if own != move(line.target.id) || own.width != 0 || own.height != 0 { ids.insert(line.id); continue }
            let drawn = router.drawn[i]
            let covers = router.units.contains { $0.rect.insetBy(dx: -3, dy: -3).intersects(drawn.bounds.union(drawn.words)) && !line.own.contains($0.id) && move($0.id) != own
                && ($0.rect.intersects(drawn.words) || drawn.points.contains(where: $0.rect.insetBy(dx: -3, dy: -3).contains)) }
            if covers || router.titles.contains(where: { $0.rect.intersects(drawn.bounds) && move($0.id) != own && $0.id != line.source.id && $0.id != line.target.id && drawn.points.contains(where: $0.rect.contains) }) { ids.insert(line.id) }
        }
        if !ids.isEmpty { router.settle(ids, in: &document) }
    }

    private func save(_ chosen: [Int], in document: inout DocumentModel) {
        for i in chosen {
            let link = lines[i].link
            guard var saved = document.links[link.id], (saved.curvatureOffset, saved.labelPosition) != (link.curvatureOffset, link.labelPosition) || saved.way != link.way else { continue }
            saved.curvatureOffset = link.curvatureOffset
            saved.labelPosition = link.labelPosition
            saved.way = link.way
            document.links[link.id] = saved
        }
    }

    // MARK: - Ways

    private func span(_ i: Int) -> CGFloat { lines[i].source.center.distance(to: lines[i].target.center) }

    private static func draw(_ c: CubicBezier) -> Drawn {
        var drawn = Drawn()
        drawn.points.reserveCapacity(steps + 1)
        var low = c.p0, high = c.p0, last = c.p0
        for w in weights {
            let p = CGPoint(x: w.0 * c.p0.x + w.1 * c.p1.x + w.2 * c.p2.x + w.3 * c.p3.x, y: w.0 * c.p0.y + w.1 * c.p1.y + w.2 * c.p2.y + w.3 * c.p3.y)
            low.x = min(low.x, p.x); low.y = min(low.y, p.y); high.x = max(high.x, p.x); high.y = max(high.y, p.y)
            let dx = p.x - last.x, dy = p.y - last.y
            drawn.length += (dx * dx + dy * dy).squareRoot()
            last = p
            drawn.points.append(p)
        }
        drawn.bounds = CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
        return drawn
    }

    /// Whether a line still runs in its first direction where an arrow ends.
    private static func isCalm<P: Collection>(_ points: P, from end: CGPoint, along direction: CGPoint) -> Bool where P.Element == CGPoint {
        var last = end
        for point in points where point != end {
            let away = point.distance(to: end)
            if away >= 16 {
                let step = last.distance(to: end), reached = last.lerp(to: point, t: (16 - step) / max(away - step, 0.01)) - end
                return reached.x * direction.x + reached.y * direction.y > 16 * 0.85
            }
            last = point
        }
        return true
    }

    private func detour(_ drawn: Drawn, _ i: Int) -> CGFloat { max(0, drawn.length - max(40, span(i))) / 32 + drawn.length / 400 }

    private func straight(_ i: Int) -> Way {
        let drawn = Self.draw(LinkGeometry.curve(offset: 0, way: nil, source: lines[i].source, target: lines[i].target))
        return Way(drawn: drawn, base: detour(drawn, i))
    }

    /// Every way worth trying, the shortest first.
    private func ways(_ i: Int) -> [Way] {
        let line = lines[i], s = line.source.center, t = line.target.center, d = t - s
        guard d.length > 1 else { return [straight(i)] }
        let n = CGPoint(x: -d.y, y: d.x).normalized, most = max(170, d.length * 1.2)
        let nearSource = line.source.effectiveRect.insetBy(dx: -10, dy: -10), nearTarget = line.target.effectiveRect.insetBy(dx: -10, dy: -10)
        var ways = [straight(i)]
        func add(_ a: CGFloat, _ b: CGFloat, _ from: CGFloat, _ to: CGFloat) {
            if nearSource.contains(s + d * from + n * a) || nearTarget.contains(s + d * to + n * b) { return }
            let way = LinkWay(skew: (a - b) / 2, from: from, to: to), offset = (a + b) / 2
            let curve = LinkGeometry.curve(offset: offset, way: way, source: line.source, target: line.target)
            let drawn = Self.draw(curve)
            // A turn right at the end would twist the arrow: it must point the way the line comes
            guard Self.isCalm(drawn.points, from: curve.p0, along: curve.tangent(at: 0)),
                  Self.isCalm(drawn.points.reversed(), from: curve.p3, along: curve.tangent(at: 1) * -1) else { return }
            ways.append(Way(offset: offset, way: way, drawn: drawn, base: detour(drawn, i)))
        }
        for a in Self.bows where abs(a) <= most { add(a, a, 0.33, 0.67) }
        for a in Self.bends where abs(a) <= most {
            for b in Self.bends where abs(b) <= most && (a != 0 || b != 0) {
                for (from, to) in Self.reaches where (from, to) == Self.reaches[0] || abs(a) + abs(b) >= 80 { add(a, b, from, to) }
            }
        }
        return ways.sorted { $0.base < $1.base }
    }

    private func best(_ i: Int, among ways: [Way]) -> (way: (Way, Drawn), price: CGFloat)? {
        var best: (way: (Way, Drawn), price: CGFloat)?
        for way in ways {
            let limit = best?.price ?? .infinity
            guard way.base < limit else { break }
            let price = price(i, way.drawn, base: way.base, below: limit)
            if price.total < limit { best = ((way, price.drawn), price.total) }
        }
        return best
    }

    private func take(_ way: (Way, Drawn), for i: Int) {
        lines[i].link.curvatureOffset = way.0.offset
        lines[i].link.way = way.0.way
        lines[i].link.labelPosition = way.1.spot
        drawn[i] = way.1
    }

    // MARK: - What a reader notices

    /// `trouble` counts only what makes a line hard to follow: hidden parts, crossed titles and covered words.
    private func price(_ i: Int, _ way: Drawn, base: CGFloat, below limit: CGFloat, spots: [CGFloat] = LinkRouter.spots) -> Price {
        let line = lines[i], p = way.points, bounds = way.bounds.insetBy(dx: -6, dy: -6)
        var trouble: CGFloat = 0, other = base
        func count(_ r: CGRect) -> Int { var n = 0; for q in p where q.x > r.minX && q.x < r.maxX && q.y > r.minY && q.y < r.maxY { n += 1 }; return n }
        func done() -> Bool { trouble + other >= limit }
        func result(_ drawn: Drawn) -> Price { Price(total: trouble + other, trouble: trouble, drawn: drawn) }

        for (id, rect) in units where rect.intersects(bounds) {
            let isEnd = id == line.source.id || id == line.target.id
            let n = count(rect.insetBy(dx: isEnd ? 4 : -6, dy: isEnd ? 4 : -6))
            if n > 0 { trouble += isEnd ? 12 : 30 + CGFloat(n) / 2 }
        }
        if done() { return result(way) }
        for (id, rect) in titles where id != line.source.id && id != line.target.id && rect.intersects(bounds) && count(rect) > 0 { trouble += 14 }
        for (id, rect) in boxes where rect.intersects(bounds) {
            if id == line.source.id || id == line.target.id {
                if count(rect.insetBy(dx: 5, dy: 5)) > 0 { trouble += 25 }
            } else if !line.own.contains(id), case let n = count(rect), n > 0 { other += 4 + CGFloat(n) * 0.35 }
        }
        if !area.contains(way.bounds) { other += CGFloat(p.count - count(area)) * 0.6 }
        if way.length < 18 { trouble += 5 } // no room for the arrow
        if done() { return result(way) }

        for (k, o) in drawn.enumerated() where k != i && !o.points.isEmpty {
            if o.bounds.intersects(bounds) {
                let (crossings, near) = meet(p, o)
                other += CGFloat(crossings) * 1.3 + CGFloat(near) * 0.45
            }
            if o.words.intersects(bounds) && count(o.words.insetBy(dx: -2, dy: -2)) > 0 { trouble += 8 }
            if done() { return result(way) }
        }

        // The words go to the freest spot on the line
        guard let size = line.words else { return result(way) }
        var drawn = way, lowest = CGFloat.infinity, covered: CGFloat = 0
        for spot in spots {
            let at = min(max(Int((spot * CGFloat(Self.steps)).rounded()), 0), Self.steps), q = p[at]
            let words = CGRect(x: q.x - size.width / 2, y: q.y - size.height / 2, width: size.width, height: size.height), room = words.insetBy(dx: -3, dy: -3)
            let shift = abs(spot - 0.5) * 4
            guard shift < lowest else { continue }
            var cover: CGFloat = 0, close: CGFloat = 0
            for (_, rect) in units where rect.intersects(room) { cover += 9 }
            for (_, rect) in titles where rect.intersects(room) { cover += 7 }
            for (k, o) in self.drawn.enumerated() where k != i {
                if o.words.intersects(room) { cover += 9 }
                if o.bounds.intersects(room), o.points.contains(where: room.contains) { close += 8 }
            }
            // Both ends must stay visible beside the words
            let shown = p.indices.filter { !words.contains(p[$0]) }, step = way.length / CGFloat(Self.steps)
            if CGFloat(shown.prefix { $0 < at }.count) * step < 10 || CGFloat(shown.reversed().prefix { $0 > at }.count) * step < 14 { cover += 8 }
            if shift + cover + close < lowest {
                (lowest, covered) = (shift + cover + close, cover)
                (drawn.words, drawn.spot) = (words, spot)
            }
        }
        trouble += covered
        other += lowest - covered
        return result(drawn)
    }

    /// How often two lines cross, and how many points of the first run right beside the second.
    private func meet(_ p: [CGPoint], _ o: Drawn) -> (crossings: Int, near: Int) {
        var crossings = 0, near = 0
        let q = o.points
        for i in 1..<p.count {
            let a = p[i - 1], b = p[i], lowX = min(a.x, b.x), highX = max(a.x, b.x), lowY = min(a.y, b.y), highY = max(a.y, b.y)
            if highX < o.bounds.minX - 7 || lowX > o.bounds.maxX + 7 || highY < o.bounds.minY - 7 || lowY > o.bounds.maxY + 7 { continue }
            var beside = i < 3 || i > p.count - 4 || i % 2 == 0
            for j in 1..<q.count {
                let c = q[j - 1], d = q[j]
                if !beside, abs(b.x - d.x) < 7, abs(b.y - d.y) < 7 { near += 1; beside = true }
                if max(c.x, d.x) < lowX || min(c.x, d.x) > highX || max(c.y, d.y) < lowY || min(c.y, d.y) > highY { continue }
                func side(_ u: CGPoint, _ v: CGPoint, _ w: CGPoint) -> CGFloat { (v.x - u.x) * (w.y - u.y) - (v.y - u.y) * (w.x - u.x) }
                if side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0 { crossings += 1 }
            }
        }
        return (crossings, near)
    }
}
