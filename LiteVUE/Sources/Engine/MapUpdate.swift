import CoreGraphics
import Foundation

/// Brings changed text back into an existing map, so a person and an AI can work on the same one.
///
/// What the map already has keeps its position, size, colours and identity. New units are placed beside what they
/// are linked to. Text may hold the whole map or only the changes: anything it leaves out stays, and is listed in
/// `missing`, because a unit an AI forgot looks the same as one it meant to remove.
public struct MapUpdate: Sendable {
    public private(set) var document: DocumentModel
    /// What changed, one sentence each (see `MapChanges`).
    public private(set) var changes: [String] = []
    /// What the reader was unsure about.
    public private(set) var report: [String] = []
    /// In the map but not in the text. Still there unless `removeMissing` was asked for.
    public private(set) var missing: [String] = []
    /// True when the text names nothing that is in the map: it is another map, not a change to this one.
    public private(set) var isUnrelated = false
    /// True when the text repeats most of the map, so what it leaves out may be meant to go. Someone who sends only
    /// changes leaves out nearly everything: then nothing is ever removed.
    public private(set) var isWhole = true

    public init(_ original: DocumentModel, with text: String, removeMissing asked: Bool = false) {
        document = original
        let old = MapLanguage.graph(from: original), new = MapLanguage.readChanges(text, to: old)
        var ids = original.nodeOrder.filter { original.nodes[$0] != nil }
        let known = ids.count, table = LookTable.current
        report = new.report

        // MARK: Which unit is which
        // Known units keep their index in `new`, so only a changed name needs a second look.
        func ties(_ graph: MapGraph, _ i: Int) -> Set<String> {
            Set(graph.links.filter { $0.from == i || $0.to == i }.map { "\($0.from == i ? -1 : $0.from) \($0.to == i ? -1 : $0.to) \($0.arrow.rawValue) \($0.wording)" })
                .union(graph.place.filter { $0.value == i }.map { "holds \($0.key)" })
        }
        let used = Set(new.links.flatMap { [$0.from, $0.to] }).union(new.placed).union(new.placed.compactMap { new.place[$0] })
            .union(new.near.flatMap { [$0.key, $0.value.anchor] })
        var same: [Int: Int] = [:] // index in the text → index in the map
        for i in new.units.indices where i < known { same[i] = i }
        let gone = (0..<known).filter { !new.declared.contains($0) && !used.contains($0) }
        isUnrelated = gone.count == known && known > 0
        for i in new.units.indices where i >= known {
            let links = ties(new, i)
            let matches = gone.filter { !links.isEmpty && ties(old, $0) == links && old.place[$0] == new.place[i] }
            let rivals = new.units.indices.filter { $0 >= known && $0 != i && ties(new, $0) == links && new.place[$0] == new.place[i] }
            if matches.count == 1, rivals.isEmpty { same[i] = matches[0] }
        }
        let renamed = Set(same.filter { $0.key >= known }.values)
        // Links that say the same in the map and the text, direction aside
        func said(_ graph: MapGraph, _ index: (Int) -> Int) -> [String] {
            graph.links.map { let ends = ($0.arrow == .source ? [$0.to, $0.from] : [$0.from, $0.to]).map(index); return "\($0.arrow == .target || $0.arrow == .source ? ends : ends.sorted()) \($0.wording)" }
        }
        let repeated = Set(said(new) { same[$0] ?? -$0 }), again = said(old) { $0 }.filter(repeated.contains).count
        isWhole = (new.declared.filter { same[$0] != nil }.count + again) * 2 >= known + old.links.count
        let isWhole = isWhole, removeMissing = asked && isWhole
        if asked, !isWhole { report.append("the text holds only part of the map, so nothing was removed; send the complete text to remove something") }

        // MARK: Units
        var idOf: [Int: UUID] = [:], fresh: [UUID] = []
        for i in new.units.indices {
            if let j = same[i] { idOf[i] = ids[j]; continue }
            let node = MapLanguage.node(for: new.units[i])
            document.nodes[node.id] = node
            document.nodeOrder.append(node.id)
            idOf[i] = node.id
            ids.append(node.id)
            fresh.append(node.id)
        }
        for i in new.units.indices {
            guard let j = same[i], new.declared.contains(i), let id = idOf[i], var node = document.nodes[id] else { continue }
            let before = old.units[j]
            var after = new.units[i]
            if after.notes.isEmpty, !before.notes.isEmpty {
                if !removeMissing { after.notes = before.notes; missing.append("the note of “\(before.text)”") }
            }
            var tags = table.normalized(removeMissing ? after.tags : before.tags + after.tags)
            if !before.tags.contains("note") { tags.removeAll { $0 == "note" } } // a unit stays a unit, a note a note
            guard after.text != before.text || after.notes != before.notes || tags != before.tags else { continue }
            if after.text != before.text || after.notes != before.notes { // otherwise keep line breaks as they were typed
                (node.label, node.notes) = MapLanguage.words(of: after, asNote: node.isTextNote)
            }
            if tags != before.tags, !node.isTextNote {
                let chosen = table.looksChosen(node)
                node.tags = tags
                if chosen { node.hasOwnLook = true } else { table.restyle(&node) }
            }
            if !node.isContainer {
                let size = LayoutEngine.fittingSize(for: node)
                node.width = max(node.width, size.width)
                node.height = max(node.height, size.height)
            }
            document.nodes[id] = node
        }

        // MARK: Boxes
        var toSeat: [UUID] = fresh
        for i in new.units.indices {
            guard let id = idOf[i] else { continue }
            var box = new.place[i].flatMap { idOf[$0] }
            let current = document.nodes[id]?.parentID
            if let current, i < known, new.declared.contains(i), !new.placed.contains(i) { // named, but its box is not
                if removeMissing { box = nil } else { missing.append("“\(new.units[i].text) in \(document.nodes[current]?.label ?? "?")”") }
            }
            guard box != current else { continue }
            if let box, ContainmentEngine.isAncestor(potentialAncestorID: id, of: box, in: document) {
                report.append("“\(new.units[i].text)” cannot be inside itself, ignored")
                continue
            }
            if let box, !ContainmentEngine.canNest([id], into: box, in: document) {
                report.append("“\(new.units[i].text)” would be nested too deep, left where it is")
                continue
            }
            if let current { document.nodes[current]?.childIDs.removeAll { $0 == id } }
            document.nodes[id]?.parentID = box
            if let box {
                document.nodes[box]?.childIDs.append(id)
                if var node = document.nodes[box], !node.isContainer { // a unit that holds units now looks like a box
                    let chosen = table.looksChosen(node)
                    node.isContainer = true
                    if !chosen { node.shape = .roundedRect; table.restyle(&node) }
                    document.nodes[box] = node
                }
            }
            if !fresh.contains(id) { toSeat.append(id) }
        }

        // MARK: Links
        // "A <- B" says the same as "B -> A", and "A -- B" the same as "B -- A"
        struct Ends: Hashable {
            let a: UUID, b: UUID, flipped: Bool
            init(_ from: UUID, _ to: UUID, _ arrow: LinkArrowState) {
                flipped = arrow == .source || (arrow != .target && to.uuidString < from.uuidString)
                (a, b) = flipped ? (to, from) : (from, to)
            }
            static func == (l: Ends, r: Ends) -> Bool { l.a == r.a && l.b == r.b }
            func hash(into hasher: inout Hasher) { hasher.combine(a); hasher.combine(b) }
        }
        func direction(_ arrow: LinkArrowState) -> LinkArrowState { arrow == .source ? .target : arrow }
        var spare: [Ends: [UUID]] = [:]
        for id in document.linkOrder { if let l = document.links[id] { spare[Ends(l.sourceNodeID, l.targetNodeID, l.arrowState), default: []].append(id) } }
        func wording(_ id: UUID) -> String { document.links[id]!.label.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces) }
        func say(_ l: LinkModel) -> String { "“\(name(l.sourceNodeID)) \(l.label.isEmpty ? "→" : l.label) \(name(l.targetNodeID))”" }
        func name(_ id: UUID) -> String { document.nodes[id]?.label.components(separatedBy: "\n").first?.strippedFormattingPrefix ?? "?" }
        var newLinks: [UUID] = [], rest: [MapGraph.Link] = []
        for link in new.links { // unchanged ones first, so they are not taken for a changed one
            let ends = Ends(idOf[link.from]!, idOf[link.to]!, link.arrow)
            if let k = spare[ends]?.firstIndex(where: { wording($0) == link.wording && direction(document.links[$0]!.arrowState) == direction(link.arrow) }) { spare[ends]!.remove(at: k) } else { rest.append(link) }
        }
        // Other words between the same two units: a changed link in a complete text, otherwise a second one, because
        // someone who sends only changes does not mention the first. "an Estimate" for "a Quote" is still the same.
        func plain(_ s: String) -> String { s.lowercased().split(separator: " ").filter { !["a", "an", "the"].contains($0) }.joined(separator: " ") }
        for link in rest {
            let from = idOf[link.from]!, to = idOf[link.to]!, ends = Ends(from, to, link.arrow)
            if !isWhole, link.wording.isEmpty, spare[ends]?.isEmpty == false { spare[ends]!.removeFirst(); continue } // just named again
            if let k = spare[ends]?.firstIndex(where: { isWhole || wording($0).isEmpty || plain(wording($0)) == plain(link.wording) }) {
                let id = spare[ends]!.remove(at: k)
                document.links[id]!.label = link.wording
                if direction(document.links[id]!.arrowState) != direction(link.arrow) {
                    (document.links[id]!.sourceNodeID, document.links[id]!.targetNodeID, document.links[id]!.arrowState) = (from, to, link.arrow)
                }
            } else {
                let model = LinkModel(label: link.wording, sourceNodeID: from, targetNodeID: to, arrowState: link.arrow)
                document.links[model.id] = model
                document.linkOrder.append(model.id)
                newLinks.append(model.id)
            }
        }

        // MARK: What the text leaves out
        let leftOver = Set(spare.values.flatMap { $0 }), lostUnits = gone.filter { !renamed.contains($0) }.map { ids[$0] }
        let lostLinks = document.linkOrder.filter(leftOver.contains)
        let names = lostUnits.map { "“\(name($0))”" } + lostLinks.map { "link " + say(document.links[$0]!) }
        if removeMissing {
            let gone = Set(lostUnits)
            document.linkOrder.removeAll { id in
                let link = document.links[id]!
                guard leftOver.contains(id) || gone.contains(link.sourceNodeID) || gone.contains(link.targetNodeID) else { return false }
                document.links[id] = nil
                return true
            }
            for id in lostUnits { // what a removed box holds moves up, unless it is removed too
                guard let node = document.nodes[id] else { continue }
                let children = node.childIDs.filter { document.nodes[$0] != nil }
                for child in children { document.nodes[child]?.parentID = node.parentID }
                if let parent = node.parentID {
                    document.nodes[parent]?.childIDs.removeAll { $0 == id }
                    document.nodes[parent]?.childIDs += children
                }
                document.nodes[id] = nil
            }
            document.nodeOrder.removeAll(where: gone.contains)
            for index in document.pathways.indices { document.pathways[index].entries.removeAll { gone.contains($0.nodeID) } }
            for (id, node) in document.nodes where node.placeHint.map({ gone.contains($0.anchorID) }) == true { document.nodes[id]?.placeHint = nil }
        } else { missing = names + missing }

        for (i, near) in new.near { document.nodes[idOf[i]!]?.placeHint = PlaceHint(anchorID: idOf[near.anchor]!, side: near.side) }
        if !new.title.isEmpty, new.title != old.title { document.title = new.title }
        seat(toSeat.filter { document.nodes[$0] != nil }, fresh: Set(fresh), sizes: original.nodes.mapValues(\.effectiveRect.size))
        // Links that now run behind a new or moved unit look for a clear way too, unless they were shaped by hand
        LayoutEngine.routeLinks(newLinks, in: &document)
        LinkRouter.settle(Set(LayoutEngine.links(crossing: Set(toSeat), in: document)), in: &document)
        changes = MapChanges(from: original, to: document).sentences
    }

    // MARK: - Placing

    /// Gives new and moved units a free spot; everything else stays, or makes room as one block.
    private mutating func seat(_ units: [UUID], fresh: Set<UUID>, sizes: [UUID: CGSize]) {
        func depth(_ id: UUID) -> Int { ContainmentEngine.nestingDepth(of: id, in: document) }
        func corner(_ box: NodeModel) -> CGPoint {
            CGPoint(x: box.x + LayoutConstants.containerPadding, y: box.y + ContainmentEngine.effectiveHeaderHeight(for: box) + LayoutConstants.containerPadding)
        }
        func move(_ id: UUID, to spot: CGPoint) {
            guard let node = document.nodes[id] else { return }
            ContainmentEngine.translateHierarchy(rootID: id, delta: CGPoint(x: spot.x - node.x, y: spot.y - node.y), in: &document)
        }
        let outer = units.sorted { depth($0) < depth($1) }
        // A new box around existing units belongs where those units were
        var wish: [UUID: CGPoint] = [:]
        for id in fresh {
            let rects = (document.nodes[id]?.childIDs ?? []).filter { !fresh.contains($0) }.compactMap { document.nodes[$0]?.effectiveRect }
            if let x = rects.map(\.minX).min(), let y = rects.map(\.minY).min() { wish[id] = CGPoint(x: x, y: y) }
        }
        // Start inside the box, so its size is not stretched towards where the unit came from
        for id in outer { if let box = document.nodes[id]?.parentID.flatMap({ document.nodes[$0] }) { move(id, to: corner(box)) } }
        let moving = Set(units)
        for id in outer where document.nodes[id]?.parentID.map({ !moving.contains($0) }) ?? true {
            ContainmentEngine.applyNestingFonts(rootID: id, in: &document)
        }
        for id in fresh where document.nodes[id]?.isContainer == false {
            let size = LayoutEngine.fittingSize(for: document.nodes[id]!)
            (document.nodes[id]!.width, document.nodes[id]!.height) = (size.width, size.height)
        }
        // Units that grew, by longer words or by becoming a box: neighbours make room before anything is placed
        for id in document.nodeOrder.filter({ !moving.contains($0) }).sorted(by: { depth($0) > depth($1) }) {
            guard let node = document.nodes[id], let size = sizes[id], node.effectiveRect.size != size else { continue }
            ContainmentEngine.makeRoom(for: id, grownFrom: CGRect(origin: node.effectiveRect.origin, size: size), in: &document)
            if let parent = node.parentID { ContainmentEngine.refitContainerBounds(containerID: parent, in: &document) }
        }
        // New boxes are arranged first, apart from the map, so their size is known before they are placed
        let first = outer.filter { document.nodes[$0]?.parentID.map { !fresh.contains($0) } ?? true }
        for id in first where fresh.contains(id) && document.nodes[id]?.childIDs.isEmpty == false {
            let parent = document.nodes[id]?.parentID
            document.nodes[id]?.parentID = nil
            LayoutEngine.layoutContainer(id, keeping: Set(document.nodes.keys).subtracting(fresh), in: &document)
            document.nodes[id]?.parentID = parent
        }
        var waiting = Set(first)
        for id in first {
            guard let node = document.nodes[id] else { continue }
            let neighbours = document.nodeOrder.filter { $0 != id && document.nodes[$0]?.parentID == node.parentID && !waiting.contains($0) }
            func isFree(_ rect: CGRect) -> Bool { !neighbours.contains { document.nodes[$0]!.effectiveRect.intersects(rect) } }
            waiting.remove(id)
            var isPlaced = false
            if let spot = wish[id] {
                let before = document
                move(id, to: spot)
                ContainmentEngine.makeRoom(for: id, grownFrom: CGRect(origin: spot, size: CGSize(width: 1, height: 1)), in: &document)
                isPlaced = isFree(document.nodes[id]!.effectiveRect)
                if !isPlaced { document = before }
            }
            if !isPlaced {
                let taken = neighbours.compactMap { document.nodes[$0]?.effectiveRect }
                move(id, to: freeSpot(for: node, among: neighbours, taken: taken, corner: node.parentID.flatMap { document.nodes[$0] }.map(corner)))
            }
            // The boxes around it grow, and push their own neighbours aside if they must
            var box = node.parentID
            while let current = box, let before = document.nodes[current]?.effectiveRect {
                ContainmentEngine.refitContainerBounds(containerID: current, in: &document)
                ContainmentEngine.makeRoom(for: current, grownFrom: before, in: &document)
                box = document.nodes[current]?.parentID
            }
        }
    }

    /// Beside the first unit it is linked to or placed near, at the first side with room; else below everything.
    private func freeSpot(for node: NodeModel, among neighbours: [UUID], taken: [CGRect], corner: CGPoint?) -> CGPoint {
        let size = node.effectiveRect.size, inside = ContainmentEngine.allDescendantIDs(of: node.id, in: document).union([node.id])
        let around = Set(neighbours)
        func block(_ id: UUID) -> UUID? {
            var current: UUID? = id
            while let c = current { if around.contains(c) { return c }; current = document.nodes[c]?.parentID }
            return nil
        }
        var anchors: [(UUID, PlaceHint.Side)] = []
        if let hint = node.placeHint, let anchor = block(hint.anchorID) { anchors.append((anchor, hint.side)) }
        for link in document.linkOrder.compactMap({ document.links[$0] }) {
            if inside.contains(link.sourceNodeID), let other = block(link.targetNodeID) { anchors.append((other, .above)) }
            if inside.contains(link.targetNodeID), let other = block(link.sourceNodeID) { anchors.append((other, .below)) }
        }
        // In a box, a place above the title or left of the edge would shift everything in it
        for (anchor, side) in anchors {
            guard let rect = document.nodes[anchor]?.effectiveRect else { continue }
            let gapX: CGFloat = 90, gapY: CGFloat = 58
            let below = CGPoint(x: rect.midX - size.width / 2, y: rect.maxY + gapY), above = CGPoint(x: below.x, y: rect.minY - gapY - size.height)
            let right = CGPoint(x: rect.maxX + gapX, y: rect.midY - size.height / 2), left = CGPoint(x: rect.minX - gapX - size.width, y: right.y)
            let sides: [CGPoint]
            switch side {
            case .above: sides = [above, right, left, below]
            case .left: sides = [left, right, below, above]
            case .right, .near: sides = [right, below, left, above]
            case .below: sides = [below, right, left, above]
            }
            for step in 0..<4 {
                for base in sides {
                    let vertical = base.x == below.x
                    for sign in step == 0 ? [CGFloat(0)] : [1, -1] {
                        let shift = sign * CGFloat(step)
                        let spot = vertical ? CGPoint(x: base.x + shift * (size.width + 26), y: base.y) : CGPoint(x: base.x, y: base.y + shift * (size.height + 26))
                        if let corner, spot.x < corner.x || spot.y < corner.y { continue }
                        let rect = CGRect(origin: spot, size: size).insetBy(dx: -12, dy: -12)
                        if !taken.contains(where: rect.intersects) { return spot }
                    }
                }
            }
        }
        guard let left = taken.map(\.minX).min(), let bottom = taken.map(\.maxY).max() else { return corner ?? CGPoint(x: node.x, y: node.y) }
        return CGPoint(x: left, y: bottom + 40)
    }
}
