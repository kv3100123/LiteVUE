import CoreGraphics
import Foundation

/// Automatic layout for linked, nested maps.
///
/// Inside out: every open box is arranged first, then treated as one block in the group around it. A group is split
/// into connected parts; each part is drawn in layers that follow its links (both directions are tried and the better
/// one kept), long links reserve a free lane through the layers they pass; units that are nearly all linked to each other
/// may go around an oval instead. The parts are packed beside each other
/// with unlinked units in a grid. A unit with a `placeHint` travels with its anchor as one block. Links are then bent just enough to miss boxes and labels.
///
/// Guarantees (tested on random maps): siblings never overlap, children stay inside their box, and the same map always
/// gives the same drawing. Works on indices, never on UUID order, for that last reason.
public enum LayoutEngine {
    static let targetAspect: CGFloat = 1.6
    static let unitGap: CGFloat = 26
    static let partGap: CGFloat = 44

    // MARK: - Entry points

    /// Lays out the whole map and routes its links.
    public static func layoutMap(in document: inout DocumentModel) {
        let roots = readingOrder(document.nodeOrder.filter { document.nodes[$0]?.parentID == nil }, in: document)
        guard !roots.isEmpty else { return }
        let origin = CGPoint(x: roots.map { document.nodes[$0]!.x }.min()!, y: roots.map { document.nodes[$0]!.y }.min()!)
        keepBest(&document) { map, care in
            for id in roots { arrangeInside(id, care: care, in: &map) }
            place(roots, at: origin, care: care, in: &map)
        }
    }

    private static let screenHeight: CGFloat = 900

    /// Lays the map out with more or less care for a straight way for every link, and keeps what reads best when it is
    /// finished: large text when the whole map is on screen, few links behind units. A map that fits the screen at full
    /// size gains nothing by being smaller, so there clear lines decide. The first one wins a tie.
    private static func keepBest(_ document: inout DocumentModel, _ layout: (inout DocumentModel, CGFloat) -> Void) {
        var best: DocumentModel?, lowest = CGFloat.infinity
        for care in [0.4, 0.15, 0.08, 0] as [CGFloat] {
            var map = document
            layout(&map, care)
            bendLinks(in: &map)
            let quality = quality(of: map)
            let price = log(max(quality.size.width / targetAspect, quality.size.height, screenHeight))
                + 0.08 * CGFloat(quality.linksThroughBoxes) + 0.03 * CGFloat(quality.labelClashes)
            if price < lowest - 0.02 { lowest = price; best = map }
        }
        if let best { document = best }
        routeLinks(document.linkOrder, in: &document)
    }

    /// For a new large map: every box on the canvas closed, so it can be taken in at a glance and opened box by box.
    /// Does nothing to a small map or one without at least two boxes.
    public static func makeOverview(in document: inout DocumentModel) {
        let roots = readingOrder(document.nodeOrder.filter { document.nodes[$0]?.parentID == nil }, in: document)
        let boxes = roots.filter { document.nodes[$0]?.childIDs.isEmpty == false }
        guard document.nodes.count >= MapLanguage.partsFrom, boxes.count > 1 else { return }
        // Boxes in a full box are closed too, so that opening it shows one view, not everything
        let full = document.nodeOrder.filter { document.nodes[$0]?.childIDs.isEmpty == false && Readability.load(of: $0, in: document) > Readability.comfortable }
        let inner = full.flatMap { document.nodes[$0]!.childIDs }.filter { document.nodes[$0]?.childIDs.isEmpty == false }
        if !inner.isEmpty {
            for id in inner { document.nodes[id]?.isCollapsed = true }
            layoutMap(in: &document)
        }
        for id in boxes { document.nodes[id]?.isCollapsed = true }
        let origin = CGPoint(x: document.nodes[roots[0]]!.x, y: document.nodes[roots[0]]!.y)
        keepBest(&document) { map, care in
            place(roots, at: origin, care: care, in: &map)
        }
    }

    /// Lays out one box and everything in it; its top-left corner stays where it was.
    /// Boxes in `keeping` are moved as they are, not rearranged inside.
    public static func layoutContainer(_ id: UUID, keeping: Set<UUID> = [], in document: inout DocumentModel) {
        guard let before = document.nodes[id] else { return }
        arrangeInside(id, keeping: keeping, in: &document)
        guard let after = document.nodes[id] else { return }
        ContainmentEngine.translateHierarchy(rootID: id, delta: CGPoint(x: before.x - after.x, y: before.y - after.y), in: &document)
        if let parent = after.parentID { ContainmentEngine.refitContainerBounds(containerID: parent, in: &document) }
        let inside = ContainmentEngine.allDescendantIDs(of: id, in: document).union([id])
        routeLinks(document.linkOrder.filter { document.links[$0].map { inside.contains($0.sourceNodeID) && inside.contains($0.targetNodeID) } ?? false }, in: &document)
    }

    /// True when something inside the box is linked to something else inside it, so order matters more than a grid.
    public static func hasLinks(inside id: UUID, in document: DocumentModel) -> Bool {
        let inside = ContainmentEngine.allDescendantIDs(of: id, in: document)
        return document.links.values.contains { inside.contains($0.sourceNodeID) && inside.contains($0.targetNodeID) }
    }

    /// Size a unit needs to show its label (and notes) without squeezing.
    public static func fittingSize(for node: NodeModel) -> CGSize {
        let font = node.fontSize
        if node.isTextNote {
            let longest = node.label.components(separatedBy: "\n").map { GeometryMath.boldTextLineWidth($0, fontSize: font * 1.15) }.max() ?? 0
            let width = min(230, max(130, longest + 26))
            return CGSize(width: width, height: ceil(GeometryMath.textNoteContentHeight(for: node.label, fontSize: font, width: width)) + 4)
        }
        var width: CGFloat = 0, lines: CGFloat = 0
        for line in node.label.components(separatedBy: "\n") {
            let full = GeometryMath.boldTextLineWidth(line, fontSize: font)
            width = max(width, min(full, 210))
            lines += max(1, ceil(full / 185)) // wrapped lines are never perfectly filled
        }
        var height = lines * font * 1.25
        if !node.notes.isEmpty {
            let longest = node.notes.components(separatedBy: "\n").map { GeometryMath.boldTextLineWidth($0, fontSize: 10) }
            width = max(width, min(longest.max() ?? 0, 210))
            height += 5 + longest.reduce(0) { $0 + max(1, ceil($1 / max(60, min(width, 185)))) } * 13
        }
        switch node.shape {
        case .diamond: return CGSize(width: max(96, width * 1.55 + 30), height: max(64, height * 1.7 + 30))
        case .ellipse: return CGSize(width: max(90, width * 1.18 + 34), height: max(44, height * 1.25 + 26))
        default: return CGSize(width: max(76, width + 34), height: max(38, height + 22))
        }
    }

    // MARK: - Boxes, inside out

    private static func readingOrder(_ ids: [UUID], in document: DocumentModel) -> [UUID] {
        ids.enumerated().filter { document.nodes[$0.element] != nil }.sorted { a, b in
            let p = document.nodes[a.element]!, q = document.nodes[b.element]!
            return (p.y, p.x, CGFloat(a.offset)) < (q.y, q.x, CGFloat(b.offset))
        }.map(\.element)
    }

    private static func arrangeInside(_ id: UUID, keeping: Set<UUID> = [], care: CGFloat = 0.4, in document: inout DocumentModel) {
        guard let box = document.nodes[id], box.isContainer, !box.isCollapsed, !box.childIDs.isEmpty else { return }
        let children = readingOrder(box.childIDs, in: document)
        for child in children where !keeping.contains(child) { arrangeInside(child, keeping: keeping, care: care, in: &document) }
        place(children, at: CGPoint(x: box.x, y: box.y), care: care, in: &document)
        ContainmentEngine.tightFitContainerBounds(containerID: id, in: &document)
        // A title wider than its contents leaves the box wider too: center the contents in it
        guard let fitted = document.nodes[id] else { return }
        let rects = children.compactMap { document.nodes[$0]?.effectiveRect }
        guard let left = rects.map(\.minX).min(), let right = rects.map(\.maxX).max() else { return }
        let shift = ((fitted.x + fitted.width) - right - (left - fitted.x)) / 2
        if shift > 0.5 {
            for child in children { ContainmentEngine.translateHierarchy(rootID: child, delta: CGPoint(x: shift, y: 0), in: &document) }
        }
    }

    private static func place(_ ids: [UUID], at origin: CGPoint, care: CGFloat, in document: inout DocumentModel) {
        for (id, point) in arrange(ids, care: care, in: document) {
            guard let node = document.nodes[id] else { continue }
            ContainmentEngine.translateHierarchy(rootID: id, delta: CGPoint(x: origin.x + point.x - node.x, y: origin.y + point.y - node.y), in: &document)
        }
    }

    // MARK: - One group of siblings

    struct Edge { var from: Int; var to: Int; var label: CGFloat }
    /// `heart` is the point links aim at: the anchor's own center, not the middle of it and its notes.
    struct Block { var points: [Int: CGPoint]; var size: CGSize; var heart = CGPoint.zero }

    /// Top-left corner for every id, relative to the group's own origin.
    static func arrange(_ ids: [UUID], care: CGFloat, in document: DocumentModel) -> [(UUID, CGPoint)] {
        let index = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
        // A link from deep inside one block to deep inside another pulls on the two blocks
        func block(of id: UUID) -> Int? {
            var current: UUID? = id
            while let c = current { if let i = index[c] { return i }; current = document.nodes[c]?.parentID }
            return nil
        }
        var edges: [Edge] = []
        for link in document.linkOrder.compactMap({ document.links[$0] }) {
            guard let a = block(of: link.sourceNodeID), let b = block(of: link.targetNodeID), a != b else { continue }
            var width: CGFloat = 0
            if !link.label.isEmpty,
               let source = document.nodes[ContainmentEngine.visibleAncestor(for: link.sourceNodeID, in: document)],
               let target = document.nodes[ContainmentEngine.visibleAncestor(for: link.targetNodeID, in: document)] {
                width = GeometryMath.linkLabelSize(for: link.label, fontSize: LinkGeometry.labelFontSize(source, target)).width
            }
            // "A <- B" points from B to A
            edges.append(link.arrowState == .source ? Edge(from: b, to: a, label: width) : Edge(from: a, to: b, label: width))
        }
        let sizes = ids.map { document.nodes[$0]?.effectiveRect.size ?? .zero }

        var linked: [Int: [Int: CGFloat]] = [:]
        for e in edges {
            linked[e.from, default: [:]][e.to] = max(linked[e.from]?[e.to] ?? 0, e.label)
            linked[e.to, default: [:]][e.from] = max(linked[e.to]?[e.from] ?? 0, e.label)
        }

        // Units that want to be beside another one: glue them to it, so the pair moves as one block
        var holder: [Int: Int] = [:], held: [Int: [(Int, PlaceHint.Side)]] = [:]
        for (i, id) in ids.enumerated() {
            guard let hint = document.nodes[id]?.placeHint, let anchor = block(of: hint.anchorID), anchor != i else { continue }
            // Linked units are drawn close anyway, and with room for the link's words
            if hint.side == .near, linked[i]?[anchor] != nil { continue }
            var above: Int? = anchor, loops = false
            while let a = above { if a == i { loops = true; break }; above = holder[a] }
            if !loops { holder[i] = anchor; held[anchor, default: []].append((i, hint.side)) }
        }
        func top(_ i: Int) -> Int { var i = i; while let h = holder[i] { i = h }; return i }
        /// The anchor with everything beside it. "near" goes where the links do not: right in a column, below in a row.
        func cluster(_ i: Int, vertical: Bool) -> Block {
            var points = [i: CGPoint.zero], area = CGRect(origin: .zero, size: sizes[i])
            let gap: CGFloat = 16
            for side in [PlaceHint.Side.above, .below, .left, .right] {
                let kept = (held[i] ?? []).filter { ($0.1 == .near ? (vertical ? .right : .below) : $0.1) == side }.map(\.0)
                let members = kept.map { cluster($0, vertical: vertical) }
                let core = area
                let stacked = side == .left || side == .right
                // Room for the words of a link between the two
                let words = kept.compactMap { linked[i]?[$0] }.max()
                let away = words.map { stacked ? max(52, $0 + 40) : ($0 > 0 ? 58 : 36) } ?? gap
                var offset: CGFloat = 0
                let length = members.reduce(CGFloat(0)) { $0 + (stacked ? $1.size.height : $1.size.width) } + gap * CGFloat(max(0, members.count - 1))
                for member in members {
                    let anchor = CGRect(origin: .zero, size: sizes[i])
                    let across = (stacked ? anchor.midY : anchor.midX) - length / 2 + offset
                    let at: CGPoint
                    switch side {
                    case .above: at = CGPoint(x: across, y: core.minY - away - member.size.height)
                    case .left: at = CGPoint(x: core.minX - away - member.size.width, y: across)
                    case .right: at = CGPoint(x: core.maxX + away, y: across)
                    default: at = CGPoint(x: across, y: core.maxY + away)
                    }
                    for (k, p) in member.points { points[k] = CGPoint(x: at.x + p.x, y: at.y + p.y) }
                    area = area.union(CGRect(origin: at, size: member.size))
                    offset += (stacked ? member.size.height : member.size.width) + gap
                }
            }
            return Block(points: points.mapValues { CGPoint(x: $0.x - area.minX, y: $0.y - area.minY) }, size: area.size,
                         heart: CGPoint(x: sizes[i].width / 2 - area.minX, y: sizes[i].height / 2 - area.minY))
        }
        func opened(_ block: Block, _ clusters: [Int: Block]) -> Block {
            var points: [Int: CGPoint] = [:]
            for (i, p) in block.points { for (k, q) in clusters[i]!.points { points[k] = CGPoint(x: p.x + q.x, y: p.y + q.y) } }
            return Block(points: points, size: block.size)
        }
        edges = edges.map { Edge(from: top($0.from), to: top($0.to), label: $0.label) }.filter { $0.from != $0.to }
        let rows = Dictionary(uniqueKeysWithValues: ids.indices.filter { holder[$0] == nil }.map { ($0, cluster($0, vertical: false)) })
        let columns = Dictionary(uniqueKeysWithValues: ids.indices.filter { holder[$0] == nil }.map { ($0, cluster($0, vertical: true)) })
        let rowSizes = ids.indices.map { rows[$0]?.size ?? .zero }
        let empty = Block(points: [:], size: .zero)
        let rowBlocks = ids.indices.map { rows[$0] ?? empty }, columnBlocks = ids.indices.map { columns[$0] ?? empty }

        var blocks: [Block] = [], loose: [Int] = []
        for part in connectedParts(count: ids.count, edges: edges) where holder[part[0]] == nil {
            if part.count == 1 { loose.append(part[0]); continue }
            let own = edges.filter { part.contains($0.from) }
            // Both directions, and for big parts also fuller layers. The best screen shape wins, but not at the
            // price of links running through units; the first one wins a tie.
            var best: Block?, lowest = CGFloat.infinity
            for fullness in part.count > 12 ? [1.4, 2.2, 3.4] : [1.4] {
                let widest = max(4, Int((Double(part.count).squareRoot() * fullness).rounded(.up)))
                for vertical in [true, false] {
                    let flat = layered(part, edges: own, blocks: vertical ? columnBlocks : rowBlocks, vertical: vertical, widest: widest)
                    let price = score(flat) + care * CGFloat(blocked(flat, own, vertical ? columnBlocks : rowBlocks))
                    if price < lowest - 0.05 { lowest = price; best = opened(flat, vertical ? columns : rows) }
                }
            }
            if let chain = chain(part, own) { // a long chain reads well in rows that turn back, like a board game
                let turning = snake(chain, edges: own, blocks: rowBlocks)
                if score(turning) + 0.6 < lowest { best = opened(turning, rows) }
            }
            if isTangled(part, own) {
                let round = ring(part, edges: own, blocks: rowBlocks)
                if score(round) + care * CGFloat(blocked(round, own, rowBlocks)) + 0.2 < lowest { best = opened(round, rows) }
            }
            blocks.append(best!)
        }
        if !loose.isEmpty { blocks.append(opened(grid(loose, sizes: rowSizes), rows)) }
        return pack(blocks).map { (ids[$0.0], $0.1) }
    }

    private static func connectedParts(count: Int, edges: [Edge]) -> [[Int]] {
        var parent = Array(0..<count)
        func root(_ i: Int) -> Int { var i = i; while parent[i] != i { i = parent[i] }; return i }
        for e in edges { let a = root(e.from), b = root(e.to); if a != b { parent[max(a, b)] = min(a, b) } }
        let groups = Dictionary(grouping: 0..<count) { root($0) }
        return groups.keys.sorted().map { groups[$0]!.sorted() }
    }

    /// How small a block gets when the whole of it is shown on a screen; smaller is better (bigger text).
    private static func score(_ block: Block) -> CGFloat {
        log(max(block.size.width / targetAspect, block.size.height, 1))
    }

    /// The units in order when they form one plain chain of more than five.
    private static func chain(_ part: [Int], _ edges: [Edge]) -> [Int]? {
        guard part.count > 5 else { return nil }
        var next: [Int: Int] = [:], previous: [Int: Int] = [:]
        for e in edges where next[e.from] != e.to {
            guard next[e.from] == nil, previous[e.to] == nil else { return nil }
            next[e.from] = e.to; previous[e.to] = e.from
        }
        guard var current = part.first(where: { previous[$0] == nil }) else { return nil }
        var out = [current]
        while let n = next[current] { out.append(n); current = n }
        return out.count == part.count ? out : nil
    }

    private static func snake(_ chain: [Int], edges: [Edge], blocks: [Block]) -> Block {
        let label = min(170, edges.map(\.label).max() ?? 0), gap = max(52, label + 40), rowGap: CGFloat = label > 0 ? 58 : 40
        let wide = chain.map { blocks[$0].size.width }.max()!
        var best: Block?
        for columns in 2..<chain.count {
            var points: [Int: CGPoint] = [:], y: CGFloat = 0
            for start in stride(from: 0, to: chain.count, by: columns) {
                let row = Array(chain[start..<min(start + columns, chain.count)]), back = (start / columns) % 2 == 1
                let rise = row.map { blocks[$0].heart.y }.max()!, fall = row.map { blocks[$0].size.height - blocks[$0].heart.y }.max()!
                for (k, i) in row.enumerated() {
                    let column = CGFloat(back ? columns - 1 - k : k)
                    points[i] = CGPoint(x: column * (wide + gap) + (wide - blocks[i].size.width) / 2, y: y + rise - blocks[i].heart.y)
                }
                y += rise + fall + rowGap
            }
            let block = Block(points: points, size: CGSize(width: CGFloat(columns) * wide + CGFloat(columns - 1) * gap, height: y - rowGap))
            if best == nil || score(block) < score(best!) { best = block }
        }
        return best!
    }

    /// Nearly everything is linked to everything: there is no order to follow, and layers would hold one unit each,
    /// which draws a long strip.
    private static func isTangled(_ part: [Int], _ edges: [Edge]) -> Bool {
        (4...40).contains(part.count) && Set(edges.map { Set([$0.from, $0.to]) }).count * 2 >= part.count * 3
    }

    /// The units around an oval of a screen shape, those with links between them close to each other. A straight link
    /// between two units on a ring never runs through a third one, and the middle is free for lines and words.
    private static func ring(_ part: [Int], edges: [Edge], blocks: [Block]) -> Block {
        let n = part.count
        let local = Dictionary(uniqueKeysWithValues: part.enumerated().map { ($1, $0) })
        var weight = Array(repeating: Array(repeating: 0, count: n), count: n)
        for e in edges { let a = local[e.from]!, b = local[e.to]!; weight[a][b] += 1; weight[b][a] += 1 }
        // Seats: exchange two units as long as that brings linked ones closer
        var seat = Array(0..<n)
        func apart(_ a: Int, _ b: Int) -> Int { min(abs(a - b), n - abs(a - b)) }
        for _ in 0..<12 {
            var changed = false
            for a in 0..<n { for b in 0..<a {
                var gain = 0
                for c in 0..<n where c != a && c != b { gain += (weight[a][c] - weight[b][c]) * (apart(seat[a], seat[c]) - apart(seat[b], seat[c])) }
                if gain > 0 { seat.swapAt(a, b); changed = true }
            } }
            if !changed { break }
        }
        let words = min(170, edges.map(\.label).max() ?? 0), aside = max(52, words + 40), above: CGFloat = words > 0 ? 120 : 40
        var best: Block?
        for shape in [1, 1.6, 2.4, 3.6, 5.5] as [CGFloat] {
            for start in [0, 0.5] as [CGFloat] {
                var radius: CGFloat = 40, rects: [CGRect] = []
                repeat {
                    radius *= 1.06
                    rects = part.indices.map { k in
                        let turn = (CGFloat(seat[k]) + start) / CGFloat(n) * 2 * .pi, block = blocks[part[k]]
                        return CGRect(x: cos(turn) * radius * shape - block.heart.x, y: sin(turn) * radius - block.heart.y, width: block.size.width, height: block.size.height)
                    }
                } while rects.indices.contains { a in rects[..<a].contains { $0.insetBy(dx: -aside, dy: -above).intersects(rects[a]) } }
                let area = rects.dropFirst().reduce(rects[0]) { $0.union($1) }
                let block = Block(points: Dictionary(uniqueKeysWithValues: part.indices.map { (part[$0], CGPoint(x: rects[$0].minX - area.minX, y: rects[$0].minY - area.minY)) }), size: area.size)
                if best == nil || score(block) < score(best!) - 0.02 { best = block }
            }
        }
        return best!
    }

    /// How many straight links would run through a unit they do not belong to.
    private static func blocked(_ flat: Block, _ edges: [Edge], _ blocks: [Block]) -> Int {
        let rects = flat.points.map { ($0.key, CGRect(origin: $0.value, size: blocks[$0.key].size)) }
        func heart(_ i: Int) -> CGPoint { flat.points[i]! + blocks[i].heart }
        return edges.reduce(0) { count, edge in
            let a = heart(edge.from), b = heart(edge.to)
            let line = (1..<24).map { a.lerp(to: b, t: CGFloat($0) / 24) }
            return count + rects.filter { i, rect in i != edge.from && i != edge.to && line.contains { rect.contains($0) } }.count
        }
    }

    private static func grid(_ items: [Int], sizes: [CGSize]) -> Block {
        let area = items.reduce(CGFloat(0)) { $0 + (sizes[$1].width + unitGap) * (sizes[$1].height + unitGap) }
        let limit = max(items.map { sizes[$0].width }.max() ?? 0, (area * targetAspect).squareRoot())
        var points: [Int: CGPoint] = [:], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, width: CGFloat = 0
        for i in items {
            if x > 0, x + sizes[i].width > limit { x = 0; y += row + unitGap; row = 0 }
            points[i] = CGPoint(x: x, y: y)
            width = max(width, x + sizes[i].width)
            x += sizes[i].width + unitGap
            row = max(row, sizes[i].height)
        }
        return Block(points: points, size: CGSize(width: width, height: y + row))
    }

    /// Shelves, in the given order, about as wide as a screen shape of the total area.
    private static func pack(_ blocks: [Block]) -> [(Int, CGPoint)] {
        let area = blocks.reduce(CGFloat(0)) { $0 + ($1.size.width + partGap) * ($1.size.height + partGap) }
        let limit = max(blocks.map(\.size.width).max() ?? 0, (area * targetAspect).squareRoot())
        var out: [(Int, CGPoint)] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for block in blocks {
            if x > 0, x + block.size.width > limit { x = 0; y += row + partGap; row = 0 }
            for (i, p) in block.points { out.append((i, CGPoint(x: x + p.x, y: y + p.y))) }
            x += block.size.width + partGap
            row = max(row, block.size.height)
        }
        return out.sorted { $0.0 < $1.0 }
    }

    // MARK: - Layers

    private static func layered(_ part: [Int], edges: [Edge], blocks: [Block], vertical: Bool, widest: Int) -> Block {
        let n = part.count
        let local = Dictionary(uniqueKeysWithValues: part.enumerated().map { ($1, $0) })
        let links = edges.map { Edge(from: local[$0.from]!, to: local[$0.to]!, label: $0.label) }

        // 1. Loops: a link back to a unit still being visited is ranked the other way round
        var out = Array(repeating: [Int](), count: n), hasIncoming = Array(repeating: false, count: n)
        for e in links { out[e.from].append(e.to); hasIncoming[e.to] = true }
        var state = Array(repeating: 0, count: n), forward = Set<[Int]>()
        func visit(_ start: Int) {
            var stack = [(start, 0)]
            state[start] = 1
            while let (node, next) = stack.last {
                if next == out[node].count { state[node] = 2; stack.removeLast(); continue }
                stack[stack.count - 1].1 += 1
                let to = out[node][next]
                forward.insert(state[to] == 1 ? [to, node] : [node, to])
                if state[to] == 0 { state[to] = 1; stack.append((to, 0)) }
            }
        }
        for i in 0..<n where !hasIncoming[i] && state[i] == 0 { visit(i) }
        for i in 0..<n where state[i] == 0 { visit(i) }
        let arcs = forward.map { ($0[0], $0[1]) }.sorted { $0 < $1 }

        // 2. Layers by longest path; a start unit moves next to the first thing it links to
        var before = Array(repeating: [Int](), count: n), after = before
        for (a, b) in arcs { before[b].append(a); after[a].append(b) }
        var rank = Array(repeating: 0, count: n), waiting = before.map(\.count), queue = (0..<n).filter { before[$0].isEmpty }
        while !queue.isEmpty {
            let node = queue.removeFirst()
            for next in after[node] {
                rank[next] = max(rank[next], rank[node] + 1)
                waiting[next] -= 1
                if waiting[next] == 0 { queue.append(next) }
            }
        }
        for i in 0..<n where before[i].isEmpty { rank[i] = max(0, (after[i].map { rank[$0] }.min() ?? 1) - 1) }

        // 3. A very full layer (one unit linked to dozens) is folded into several
        var shifted = 0
        var folded = rank
        for r in 0...(rank.max() ?? 0) {
            let members = (0..<n).filter { rank[$0] == r }
            for (k, i) in members.enumerated() { folded[i] = r + shifted + k / widest }
            shifted += max(0, (members.count - 1) / widest)
        }
        rank = folded

        // 4. A link that skips layers gets a small invisible place in each, so units leave it a lane
        var size = part.map { blocks[$0].size }, heart = part.map { blocks[$0].heart }, segments: [(Int, Int)] = []
        for (a, b) in arcs {
            var previous = a
            if rank[b] - rank[a] > 1 {
                for r in (rank[a] + 1)..<rank[b] {
                    rank.append(r); size.append(CGSize(width: 4, height: 4)); heart.append(CGPoint(x: 2, y: 2))
                    segments.append((previous, rank.count - 1)); previous = rank.count - 1
                }
            }
            segments.append((previous, b))
        }
        let total = rank.count
        var up = Array(repeating: [Int](), count: total), down = up
        for (a, b) in segments { down[a].append(b); up[b].append(a) }
        var layers = (0...(rank.max() ?? 0)).map { r in (0..<total).filter { rank[$0] == r } }

        // 5. Order inside layers: sweep towards the neighbours' average, keep the order with fewest crossings
        func crossings() -> Int {
            var count = 0
            var position = Array(repeating: 0, count: total)
            for layer in layers { for (k, i) in layer.enumerated() { position[i] = k } }
            for layer in layers {
                let pairs = layer.flatMap { a in down[a].map { (position[a], position[$0]) } }
                guard pairs.count < 400 else { continue }
                for i in pairs.indices { for j in pairs.indices where j > i {
                    if (pairs[i].0 - pairs[j].0) * (pairs[i].1 - pairs[j].1) < 0 { count += 1 }
                } }
            }
            return count
        }
        var best = layers, fewest = crossings()
        for sweep in 0..<12 where fewest > 0 {
            let forwards = sweep % 2 == 0
            for r in forwards ? Array(layers.indices.dropFirst()) : Array(layers.indices.dropLast().reversed()) {
                var position: [Int: Double] = [:]
                for (k, i) in layers[forwards ? r - 1 : r + 1].enumerated() { position[i] = Double(k) }
                let keyed = layers[r].enumerated().map { (k, i) -> (Double, Int, Int) in
                    let near = (forwards ? up[i] : down[i]).compactMap { position[$0] }
                    return (near.isEmpty ? Double(k) : near.reduce(0, +) / Double(near.count), k, i)
                }
                layers[r] = keyed.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
            }
            let now = crossings()
            if now < fewest { fewest = now; best = layers }
        }
        layers = best

        // 6. Positions: pull every unit towards its neighbours, keeping order and gaps
        func lead(_ i: Int) -> CGFloat { vertical ? heart[i].x : heart[i].y } // from the near edge to the heart
        func breadth(_ i: Int) -> CGFloat { vertical ? size[i].width : size[i].height }
        func depth(_ i: Int) -> CGFloat { vertical ? size[i].height : size[i].width }
        func apart(_ a: Int, _ b: Int) -> CGFloat { breadth(a) - lead(a) + lead(b) + (a >= n && b >= n ? 5 : a >= n || b >= n ? 18 : unitGap) } // lanes run close together
        var center = Array(repeating: CGFloat(0), count: total)
        for layer in layers { for k in layer.indices.dropFirst() { center[layer[k]] = center[layer[k - 1]] + apart(layer[k - 1], layer[k]) } }
        for pass in 0..<24 {
            for layer in pass % 2 == 0 ? layers : layers.reversed() {
                let want = layer.map { i -> CGFloat in
                    let near = up[i] + down[i]
                    return near.isEmpty ? center[i] : near.reduce(CGFloat(0)) { $0 + center[$1] } / CGFloat(near.count)
                }
                var low = want, high = want
                for k in layer.indices.dropFirst() { low[k] = max(low[k], low[k - 1] + apart(layer[k - 1], layer[k])) }
                for k in layer.indices.dropLast().reversed() { high[k] = min(high[k], high[k + 1] - apart(layer[k], layer[k + 1])) }
                for k in layer.indices { center[layer[k]] = (low[k] + high[k]) / 2 }
            }
        }
        let edge = (0..<n).map { center[$0] - lead($0) }.min() ?? 0
        var points: [Int: CGPoint] = [:], along: CGFloat = 0, end: CGFloat = 0, side: CGFloat = 0
        for (r, layer) in layers.enumerated() {
            let thickness = layer.map(depth).max() ?? 0
            for i in layer where i < n {
                let main = along + (thickness - depth(i)) / 2, cross = center[i] - lead(i) - edge
                points[part[i]] = vertical ? CGPoint(x: cross, y: main) : CGPoint(x: main, y: cross)
                end = max(end, main + depth(i)); side = max(side, cross + breadth(i))
            }
            // Room between layers for the labels of the links that cross it
            let label = links.filter { min(rank[$0.from], rank[$0.to]) <= r && max(rank[$0.from], rank[$0.to]) > r }.map(\.label).max() ?? 0
            along += thickness + (vertical ? (label > 0 ? 58 : 36) : max(52, min(label, 170) + 40))
        }
        return Block(points: points, size: vertical ? CGSize(width: side, height: end) : CGSize(width: end, height: side))
    }

    // MARK: - Links

    /// What a link runs into: boxes it does not belong to, and labels.
    struct Clash { var boxes = 0; var labels = 0 }

    private struct Router {
        var rects: [(id: UUID, rect: CGRect, isBox: Bool)]
        let titles: [CGRect]
        var lines: [[CGPoint]] = []
        var labels: [CGRect] = []

        init(_ document: DocumentModel) {
            rects = document.nodeOrder.compactMap { id in
                guard let node = document.nodes[id], !ContainmentEngine.isHidden(nodeID: id, in: document) else { return nil }
                return (id, node.effectiveRect, node.isContainer && !node.isCollapsed)
            }
            titles = rects.filter(\.isBox).compactMap { document.nodes[$0.id] }.map {
                CGRect(x: $0.x, y: $0.y, width: min($0.width, ContainmentEngine.headerMinimumWidth(for: $0)), height: ContainmentEngine.headerBandHeight(for: $0))
            }
        }

        func check(_ link: LinkModel, _ source: NodeModel, _ target: NodeModel, ignoring own: Set<UUID>) -> (Clash, [CGPoint], CGRect?) {
            let geometry = LinkGeometry(link: link, source: source, target: target)
            let line = (0...32).map { geometry.bezier.point(at: CGFloat($0) / 32) }
            let xs = line.map(\.x), ys = line.map(\.y)
            let bounds = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!).insetBy(dx: -4, dy: -4)
            let label = link.label.isEmpty ? nil : geometry.labelRect(for: link.label)
            var clash = Clash()
            for item in rects {
                if !own.contains(item.id), bounds.intersects(item.rect) {
                    let rect = item.rect.insetBy(dx: -3, dy: -3)
                    if line.contains(where: { rect.contains($0) }) { clash.boxes += 1 }
                }
                if let label, !item.isBox, item.rect.intersects(label) { clash.labels += 1 }
            }
            if let label { clash.labels += titles.filter { $0.intersects(label) }.count }
            for other in labels where other.intersects(bounds) {
                if label.map({ $0.intersects(other) }) ?? false || line.contains(where: { other.contains($0) }) { clash.labels += 1 }
            }
            if let label { for other in lines where other.contains(where: { label.contains($0) }) { clash.labels += 1 } }
            return (clash, line, label)
        }

        /// How many of the 33 points of a line lie on or right beside another line.
        func touches(_ line: [CGPoint]) -> Int {
            let xs = line.map(\.x), ys = line.map(\.y)
            let area = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!).insetBy(dx: -8, dy: -8)
            let near = lines.flatMap { $0.filter(area.contains) }
            return line.filter { p in near.contains { abs($0.x - p.x) < 8 && abs($0.y - p.y) < 8 } }.count
        }
    }

    private static func ends(of item: RenderableLink, in document: DocumentModel) -> (NodeModel, NodeModel, Set<UUID>)? {
        let a = item.sourceID, b = item.targetID
        guard let source = document.nodes[a], let target = document.nodes[b] else { return nil }
        var own: Set<UUID> = [a, b]
        // A loop leaves its box: what else is in the box is in its way
        let ends = LinkGeometry.canLoop(source, target) ? [source, target].min { $0.effectiveRect.width * $0.effectiveRect.height < $1.effectiveRect.width * $1.effectiveRect.height }.map { [$0.id] }! : [a, b]
        for id in ends {
            own.formUnion(ContainmentEngine.allDescendantIDs(of: id, in: document))
            var up = document.nodes[id]?.parentID
            while let p = up { own.insert(p); up = document.nodes[p]?.parentID }
        }
        return (source, target, own)
    }

    /// Gives links the way a reader can follow best. A curve the owner shaped by hand is never touched.
    static func routeLinks(_ ids: [UUID], in document: inout DocumentModel) { LinkRouter.route(ids, in: &document) }

    /// Bends links to miss boxes and labels: a quick estimate of how well an arrangement can be drawn, for `keepBest`.
    private static func bendLinks(in document: inout DocumentModel) {
        var router = Router(document), pairs: [Set<UUID>: Int] = [:]
        for id in document.linkOrder where document.links[id]?.usesAutomaticCurvature == true { document.links[id]?.way = nil }
        for item in ContainmentEngine.visibleLinks(in: document) {
            guard let (source, target, own) = ends(of: item, in: document) else { continue }
            var best = item.link
            let id = item.id
            var found = router.check(best, source, target, ignoring: own)
            if best.usesAutomaticCurvature, !isLoop(item, in: document) {
                let pair: Set<UUID> = [best.sourceNodeID, best.targetNodeID]
                let twins = pairs[pair, default: 0]
                pairs[pair] = twins + 1
                var lowest = Double.infinity
                // Neighbours are never joined by a long detour: that reads worse than a small touch
                let reach = max(70, source.center.distance(to: target.center) * 1.0)
                search: for bend in [0, 28, -28, 60, -60, 100, -100, 150, -150, 215, -215, 300, -300, 420, -420, 580, -580] as [CGFloat] {
                    if abs(bend) > reach { break }
                    if twins > 0 && bend == 0 { continue } // a second link between the same two units must not hide the first
                    for spot in [0.5, 0.36, 0.64] as [CGFloat] {
                        var trial = best
                        trial.curvatureOffset = bend
                        trial.labelPosition = spot
                        let result = router.check(trial, source, target, ignoring: own)
                        var cost = Double(result.0.boxes) * 10 + Double(result.0.labels) * 6
                        cost += abs(Double(bend)) / 90 + (spot == 0.5 ? 0 : 0.3)
                        if cost < lowest { lowest = cost; best = trial; found = result }
                        if link(trial, hasNoLabelOr: spot) && result.0.boxes == 0 && result.0.labels == 0 { break search }
                        if trial.label.isEmpty { break }
                    }
                }
                document.links[id]?.curvatureOffset = best.curvatureOffset
                document.links[id]?.labelPosition = best.labelPosition
            }
            router.lines.append(found.1)
            if let label = found.2 { router.labels.append(label) }
        }
    }

    static func isLoop(_ item: RenderableLink, in document: DocumentModel) -> Bool {
        guard let source = document.nodes[item.sourceID], let target = document.nodes[item.targetID] else { return false }
        return LinkGeometry.canLoop(source, target)
    }

    /// Gives every loop that was not laid by hand a free place: the nearest edge, unless it would run into units, words
    /// or other lines there. Only for showing the map; nothing is saved, so loops settle again after every change.
    static func layingLoops(_ lines: [RenderableLink], in document: DocumentModel) -> [RenderableLink] {
        let free = lines.indices.filter { lines[$0].link.loop == nil && isLoop(lines[$0], in: document) }
        guard !free.isEmpty else { return lines }
        var result = lines, router = Router(document)
        func add(_ item: RenderableLink) {
            guard let (source, target, _) = ends(of: item, in: document) else { return }
            let geometry = LinkGeometry(link: item.link, source: source, target: target)
            router.lines.append((0...32).map { geometry.bezier.point(at: CGFloat($0) / 32) })
            if !item.link.label.isEmpty { router.labels.append(geometry.labelRect(for: item.link.label)) }
        }
        let open = Set(free)
        for i in lines.indices where !open.contains(i) { add(lines[i]) }
        for i in free {
            guard let (source, target, own) = ends(of: lines[i], in: document) else { continue }
            let (a, b) = (source.effectiveRect, target.effectiveRect), sourceIsBox = a.width * a.height >= b.width * b.height
            let inner = sourceIsBox ? b : a, outer = sourceIsBox ? a : b
            var best = LinkLoop(side: .right), lowest = CGFloat.infinity
            for side in LinkGeometry.sides(for: sourceIsBox ? source : target) {
                let room = (side.isUpright ? inner.height : inner.width) / 2
                for along in [0, 36, -36, 72, -72, 108, -108] as [CGFloat] where along == 0 || abs(along) < room {
                    var cost = side.distance(from: inner, to: outer) / 25 + abs(along) / 60
                    guard cost < lowest else { continue }
                    let loop = LinkLoop(side: side, along: along)
                    let (clash, line, _) = router.check(lines[i].lying(in: loop).link, source, target, ignoring: own)
                    cost += CGFloat(clash.boxes * 30 + clash.labels * 6 + min(router.touches(line), 6) * 2)
                    if cost < lowest { (best, lowest) = (loop, cost) }
                }
            }
            result[i] = lines[i].lying(in: best)
            add(result[i])
        }
        return result
    }

    /// Links whose line or words touch one of these units without ending there.
    static func links(crossing units: Set<UUID>, in document: DocumentModel) -> [UUID] {
        var router = Router(document)
        router.rects.removeAll { !units.contains($0.id) }
        return ContainmentEngine.visibleLinks(in: document).filter {
            guard let (source, target, own) = ends(of: $0, in: document) else { return false }
            let clash = router.check($0.link, source, target, ignoring: own).0
            return clash.boxes + clash.labels > 0
        }.map(\.id)
    }

    /// The centered label (or no label) is the preferred spot, so a clean result there ends the search.
    private static func link(_ link: LinkModel, hasNoLabelOr spot: CGFloat) -> Bool { link.label.isEmpty || spot == 0.5 }

    // MARK: - Measuring a layout

    public struct Quality: Equatable, Sendable {
        public var linksThroughBoxes = 0, labelClashes = 0, overlappingUnits = 0, unitsOutsideTheirBox = 0
        public var size = CGSize.zero
    }

    /// Counts what a reader would notice. Used by the tests and reported to AIs that draw a map.
    public static func quality(of document: DocumentModel) -> Quality {
        var quality = Quality(), router = Router(document)
        for item in ContainmentEngine.visibleLinks(in: document) {
            guard let (source, target, own) = ends(of: item, in: document) else { continue }
            let (clash, line, label) = router.check(item.link, source, target, ignoring: own)
            quality.linksThroughBoxes += clash.boxes
            quality.labelClashes += clash.labels
            router.lines.append(line)
            if let label { router.labels.append(label) }
        }
        let visible = router.rects.compactMap { document.nodes[$0.id] }
        for (_, siblings) in Dictionary(grouping: visible, by: \.parentID) {
            for i in siblings.indices { for j in siblings.indices where j > i {
                if siblings[i].effectiveRect.insetBy(dx: 0.5, dy: 0.5).intersects(siblings[j].effectiveRect) { quality.overlappingUnits += 1 }
            } }
        }
        for node in visible {
            guard let parent = node.parentID.flatMap({ document.nodes[$0] }) else { continue }
            if !parent.effectiveRect.insetBy(dx: -0.5, dy: -0.5).contains(node.effectiveRect) { quality.unitsOutsideTheirBox += 1 }
        }
        let all = visible.map(\.effectiveRect)
        if let first = all.first { quality.size = all.dropFirst().reduce(first) { $0.union($1) }.size }
        return quality
    }
}
