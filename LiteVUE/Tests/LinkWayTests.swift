import CoreGraphics
import Foundation

/// Arrows keep a distance, better ways, settling after a move, lines shown through units
/// (requirements/SPECIAL_LINK_DESIGN.md, 3.3 to 3.5 and 3.7 to 3.9).
@MainActor func runLinkWayTests(_ check: (Bool, String) -> Void) {
    func map(_ title: String = "Ways") -> CanvasViewModel { let vm = CanvasViewModel(); vm.document = DocumentModel(title: title); return vm }
    func unit(_ vm: CanvasViewModel, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 100, _ height: CGFloat = 44, box: Bool = false) -> UUID {
        vm.addNode(at: CGPoint(x: x, y: y), label: "Unit", width: width, height: height, isContainer: box)
    }
    @discardableResult func link(_ vm: CanvasViewModel, _ a: UUID, _ b: UUID, _ words: String = "") -> UUID {
        let l = LinkModel(label: words, sourceNodeID: a, targetNodeID: b)
        vm.document.links[l.id] = l; vm.document.linkOrder.append(l.id)
        return l.id
    }
    func shape(_ vm: CanvasViewModel, _ id: UUID) -> LinkGeometry { vm.displayedGeometry(of: vm.document.links[id]!)! }
    func line(_ vm: CanvasViewModel, _ id: UUID) -> RenderableLink { vm.cachedVisibleLinks.first { $0.id == id }! }
    func covers(_ vm: CanvasViewModel, _ node: UUID, _ id: UUID) -> Bool {
        let rect = vm.document.nodes[node]!.effectiveRect, curve = shape(vm, id).bezier
        return (0...60).contains { rect.contains(curve.point(at: CGFloat($0) / 60)) }
    }
    func ms(_ work: () -> Void) -> Double { (0..<3).map { _ in let start = Date(); work(); return -start.timeIntervalSinceNow * 1000 }.min()! }

    print("\n--- Testing 70: Arrows at One Unit Keep a Distance ---")
    do {
        let vm = map(), hub = unit(vm, 0, 300, 160, 60)
        let ids = (0..<16).map { link(vm, unit(vm, -300 + CGFloat($0) * 40, -100, 30, 20), hub) }
        let tips = ids.map { shape(vm, $0).end }
        let closest = tips.indices.flatMap { i in tips.indices.filter { $0 > i }.map { tips[i].distance(to: tips[$0]) } }.min()!
        check(closest > 11, "16 arrows at one unit: none closer than 11 (\(closest))")
        let natural = ids.map { id -> CGPoint in let l = vm.document.links[id]!; return LinkGeometry(link: l, source: vm.document.nodes[l.sourceNodeID]!, target: vm.document.nodes[hub]!).end }
        let top = tips.filter { abs($0.y - 270) < 0.5 }.map(\.x)
        check(top.count > 3 && top == top.sorted() && natural.map(\.x) == natural.map(\.x).sorted(), "They stay in the order in which they arrive")
        check(tips.allSatisfy { p in let r = vm.document.nodes[hub]!.effectiveRect.insetBy(dx: -0.1, dy: -0.1); return r.contains(p) }, "Every tip is still on the outline")

        let lone = map(), a = unit(lone, 0, 0), b = unit(lone, 300, 80), one = link(lone, a, b)
        check(line(lone, one).ends == LinkEnds(), "A single line does not change")
        for shapeType in NodeShapeType.allCases {
            let s = map(), h = unit(s, 0, 200, 90, 50)
            s.document.nodes[h]!.shape = shapeType
            let all = (0..<8).map { link(s, unit(s, -80 + CGFloat($0) * 20, -100, 10, 10), h) }.map { shape(s, $0).end }
            let gap = all.indices.dropFirst().map { all[$0].distance(to: all[$0 - 1]) }.min()!
            check(gap > 9 && all.allSatisfy { p in p.distance(to: GeometryMath.linkAnchor(for: s.document.nodes[h]!, toward: p)) < 0.5 }, "\(shapeType): arrows keep a distance on the drawn outline (\(gap))")
        }

        // A curve shaped by hand stays, the others give way
        vm.updateLinkCurvature(id: ids[8], offset: 30)
        let hand = vm.document.links[ids[8]]!
        let plain = LinkGeometry(link: hand, source: vm.document.nodes[hand.sourceNodeID]!, target: vm.document.nodes[hub]!)
        check([shape(vm, ids[8]).start, shape(vm, ids[8]).midPoint, shape(vm, ids[8]).end] == [plain.start, plain.midPoint, plain.end], "A curve shaped by hand is not moved")

        // Dragging: the same places as when everything is computed again, and no jumps
        vm.beginInteraction()
        var last = ids.map { shape(vm, $0).end }, jump: CGFloat = 0
        for _ in 0..<80 {
            vm.document.nodes[hub]!.x += 4
            let now = ids.map { shape(vm, $0).end }
            jump = max(jump, zip(last, now).map { $0.distance(to: $1) }.max()!)
            last = now
        }
        let dragged = vm.cachedVisibleLinks.map(\.ends)
        check(jump < 32, "Ends glide along the outline while a unit is dragged (largest step \(jump))")
        check(dragged == ContainmentEngine.visibleLinks(in: vm.document).map(\.ends), "While dragging, only the lines of that unit are placed again, with the same result")
        vm.commitInteraction()
    }

    print("\n--- Testing 71: Better Ways: Around Units, Bows, Titles ---")
    do {
        let vm = map(), a = unit(vm, 0, 0), b = unit(vm, 600, 0), wall = unit(vm, 300, 0, 140, 90)
        let id = link(vm, a, b, "leads to")
        check(covers(vm, wall, id), "A link drawn over a unit starts out hidden")
        LinkRouter.route([id], in: &vm.document)
        check(!covers(vm, wall, id) && !shape(vm, id).labelRect(for: "leads to").intersects(vm.document.nodes[wall]!.effectiveRect), "It finds a way around, and so do its words")
        let copy = try! DocumentModel.fromJSONData(vm.document.toJSONData())
        check(copy == vm.document && copy.links[id]!.way != nil, "The way is kept in the file")
        var old = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(vm.document.links[id]!)) as! [String: Any]
        old["way"] = nil
        check(try! JSONDecoder().decode(LinkModel.self, from: JSONSerialization.data(withJSONObject: old)).way == nil, "Files without ways open as before")
        var again = vm.document
        LinkRouter.route([id], in: &again)
        check(again == vm.document, "The same map always gives the same way")

        // Taking the handle keeps the form of the curve and makes it the person's
        let before = shape(vm, id).midPoint, form = vm.document.links[id]!.way
        vm.updateLinkCurvature(id: id, offset: vm.document.links[id]!.curvatureOffset + 40)
        let after = shape(vm, id).midPoint
        check(vm.document.links[id]!.way == form && vm.document.links[id]!.isCurvatureManual && abs(after.distance(to: before) - 30) < 8, "The handle moves the whole curve (\(before) → \(after))")
        let hand = vm.document.links[id]!
        LinkRouter.route([id], in: &vm.document); LinkRouter.settle([id], in: &vm.document)
        check(vm.document.links[id]! == hand, "From then on LiteVUE leaves it alone")
        vm.straightenLink(id: id)
        check(vm.document.links[id]!.way == nil && vm.document.links[id]!.curvatureOffset == 0 && vm.document.links[id]!.usesAutomaticCurvature, "A double-click on the handle makes it straight and automatic again")

        for (dx, dy) in [(125, 0), (0, 64)] as [(CGFloat, CGFloat)] {
            let near = map(), p = unit(near, 0, 0), q = unit(near, dx, dy), bow = link(near, p, q, "belongs to")
            LinkRouter.settle([bow], in: &near.document)
            let g = shape(near, bow), words = g.labelRect(for: "belongs to")
            check(near.document.links[bow]!.way != nil && [p, q].allSatisfy { !near.document.nodes[$0]!.effectiveRect.intersects(words) }, "Two close units (\(dx), \(dy)): the line bows out and its words are free")
            check(!words.contains(g.start) && !words.contains(g.end), "Both ends of the bow stay visible")
            near.selectNode(q)
            near.beginInteraction(); near.document.nodes[q]!.x += 400; near.commitInteraction()
            check(near.document.links[bow]!.way == nil && near.document.links[bow]!.curvatureOffset == 0, "Moved apart, it is straight again")
        }

        // Into a box from above: not through its title
        let boxed = map(), box = unit(boxed, 0, 300, 400, 220, box: true), inner = unit(boxed, -100, 330), above = unit(boxed, -300, 60)
        ContainmentEngine.dockNode(childID: inner, into: box, in: &boxed.document)
        let into = link(boxed, above, inner)
        LinkRouter.settle([into], in: &boxed.document)
        let r = boxed.document.nodes[box]!, curve = shape(boxed, into).bezier
        let title = CGRect(x: r.x, y: r.y, width: r.width, height: ContainmentEngine.headerBandHeight(for: r))
        check(!(0...100).contains { title.contains(curve.point(at: CGFloat($0) / 100)) }, "A line from above enters the box through a side")

        // A new link over a unit, drawn by hand
        let fresh = map(), s = unit(fresh, 0, 0), t = unit(fresh, 600, 0), m = unit(fresh, 300, 0, 140, 90)
        fresh.startConnecting(from: s, startPoint: .zero); fresh.updateConnecting(to: CGPoint(x: 600, y: 0)); fresh.finishConnecting(to: t)
        let made = fresh.document.linkOrder.last!
        check(!covers(fresh, m, made), "A new link finds its way at once")
        fresh.undo()
        check(fresh.document.links.isEmpty, "The link and its way are one undo step")
    }

    print("\n--- Testing 72: Lines Settle When the Person Lets Go ---")
    do {
        let vm = map(), a = unit(vm, 0, 0), b = unit(vm, 600, 0), c = unit(vm, 0, 300), d = unit(vm, 600, 300), mover = unit(vm, 300, 150, 120, 60)
        let first = link(vm, a, b), second = link(vm, c, d)
        let start = vm.document
        vm.selectNode(mover)
        vm.beginInteraction()
        for _ in 0..<15 { vm.document.nodes[mover]!.y -= 10 }
        check(vm.document.links == start.links && covers(vm, mover, first), "While dragging, lines only follow")
        check(line(vm, first).hidden.count == 1, "and show through the unit that covers them")
        vm.commitInteraction()
        check(!covers(vm, mover, first), "Let go: the covered line finds a new way")
        check(vm.document.links[second] == start.links[second], "Other lines stay as they are")
        vm.undo()
        check(vm.document == start, "The move and the new way are one undo step")
        vm.redo()
        check(!covers(vm, mover, first), "and one redo step")

        // A box with everything in it: the lines inside do not change
        let boxed = map(), box = unit(boxed, 0, 0, 700, 300, box: true)
        let kids = [CGPoint(x: -250, y: 0), CGPoint(x: 0, y: 0), CGPoint(x: 250, y: 0)].map { unit(boxed, $0.x, $0.y) }
        for kid in kids { ContainmentEngine.dockNode(childID: kid, into: box, in: &boxed.document) }
        link(boxed, kids[0], kids[2])
        let links = boxed.document.links
        boxed.beginInteraction()
        ContainmentEngine.translateHierarchy(rootID: box, delta: CGPoint(x: 90, y: 40), in: &boxed.document)
        boxed.commitInteraction()
        check(boxed.document.links == links, "Moving a box leaves the lines in it as they are")
        boxed.selectNode(kids[1]); boxed.nudgeSelected(by: CGPoint(x: 0, y: 4))
        check(!covers(boxed, kids[1], boxed.document.linkOrder[0]), "A move with the arrow keys settles lines too")
    }

    print("\n--- Testing 73: A Line Shows Through What Lies Over It ---")
    do {
        let vm = map(), a = unit(vm, 0, 0), b = unit(vm, 600, 0), over = unit(vm, 300, 0, 120, 60)
        let id = link(vm, a, b)
        vm.updateLinkCurvature(id: id, offset: 20)
        let shown = line(vm, id), curve = shape(vm, id).bezier, node = vm.document.nodes[over]!
        check(shown.hidden.count == 1, "One unit over the line: one hidden part")
        let part = curve.part(shown.hidden[0].range), range = shown.hidden[0].range
        let off = (0...20).map { k -> CGFloat in
            let t = CGFloat(k) / 20
            return part.point(at: t).distance(to: curve.point(at: range.lowerBound + (range.upperBound - range.lowerBound) * t))
        }.max()!
        check(off < 0.001, "It is exactly the same curve (\(off))")
        check(abs(part.p0.x - node.x) < 1 && abs(part.p3.x - node.effectiveRect.maxX) < 1, "It begins and ends at the outline of the unit")
        _ = unit(vm, 340, 10, 120, 60); _ = unit(vm, 480, 10, 40, 60)
        check(line(vm, id).hidden.count == 2, "Two units on top of each other count as one part, a third one apart as another")
        check(!shown.hidden[0].isOnDark, "On a light unit it keeps its colour")
        vm.document.nodes[over]!.fillColorHex = "#1E293B"
        check(line(vm, id).hidden.contains { $0.isOnDark }, "On a dark unit it is light")
        let free = map(), p = unit(free, 0, 0), q = unit(free, 300, 0)
        check(line(free, link(free, p, q)).hidden.isEmpty, "The two units of a line do not hide it")
        check(HiddenLines.visibleLinks(in: vm.document).map(\.hidden) == vm.cachedVisibleLinks.map(\.hidden), "Exports show the same parts")
        vm.beginInteraction(); vm.document.nodes[over]!.y += 300
        check(line(vm, id).hidden.count == 1 || line(vm, id).hidden[0].range.lowerBound > range.lowerBound, "Follows while a unit is dragged away")
        vm.commitInteraction()
    }

    print("\n--- Testing 74: Tangled Maps Fit the Screen, No Long Strips ---")
    do {
        /// `count` closed boxes with long titles; every pair for which `linked` says so has a link with words
        func boxes(_ count: Int, open: Int? = nil, linked: (Int, Int) -> Bool) -> DocumentModel {
            let vm = map("Tangled")
            let ids = (0..<count).map { unit(vm, CGFloat($0) * 700, 0, 260, 120, box: true) }
            for (i, id) in ids.enumerated() {
                let kid = unit(vm, CGFloat(i) * 700, 20)
                ContainmentEngine.dockNode(childID: kid, into: id, in: &vm.document)
                vm.document.nodes[id]!.label = "Department number \(i)"
                vm.document.nodes[id]!.isCollapsed = i != open
            }
            for a in 0..<count { for b in 0..<count where a < b && linked(a, b) { link(vm, ids[a], ids[b], "reports to") } }
            return vm.document
        }
        for (name, before) in [("Seven boxes, all linked", boxes(7) { _, _ in true }), ("the same with one box open", boxes(7, open: 2) { _, _ in true }),
                               ("twelve boxes, two of three pairs linked", boxes(12) { ($0 + $1) % 3 != 0 })] {
            var laid = before
            LayoutEngine.layoutMap(in: &laid)
            let q = LayoutEngine.quality(of: laid), ratio = q.size.width / q.size.height
            check(ratio < 2.5 && ratio > 0.6 && q.overlappingUnits == 0 && q.unitsOutsideTheirBox == 0, "\(name): a screen shape, nothing overlaps (\(Int(q.size.width))×\(Int(q.size.height)))")
            check(q.linksThroughBoxes <= before.links.count / 20, "\(name): the links stay clear of the units (\(q.linksThroughBoxes) of \(before.links.count))")
            var again = before
            LayoutEngine.layoutMap(in: &again)
            check(again == laid, "\(name): always the same drawing")
        }
        // Where there is an order to follow, it is still followed
        var steps = boxes(5) { $1 == $0 + 1 }
        LayoutEngine.layoutMap(in: &steps)
        let row = steps.nodeOrder.compactMap { steps.nodes[$0] }.filter { $0.isContainer }.map(\.center)
        check(zip(row, row.dropFirst()).allSatisfy { $1.x > $0.x + 1 } || zip(row, row.dropFirst()).allSatisfy { $1.y > $0.y + 1 }, "Five steps in a row stay a row or a column")
    }

    // Speed: a map with 400 units and 1,200 lines
    do {
        let vm = map("Big")
        var big = DocumentModel(title: "Big"), ids: [UUID] = []
        for i in 0..<400 { let n = NodeModel(label: "U", x: CGFloat(i % 20) * 150, y: CGFloat(i / 20) * 100, width: 80, height: 40); big.nodes[n.id] = n; big.nodeOrder.append(n.id); ids.append(n.id) }
        for i in 0..<1200 { let l = LinkModel(label: i % 3 == 0 ? "to" : "", sourceNodeID: ids[i % 400], targetNodeID: ids[(i + [1, 20, 21][i / 400]) % 400]); big.links[l.id] = l; big.linkOrder.append(l.id) }
        vm.document = big
        vm.beginInteraction()
        let frame = ms { vm.document.nodes[ids[210]]!.x += 3 }
        let before = big, moved = vm.document
        let settle = ms { var m = moved; LinkRouter.settle(since: before, in: &m) }
        vm.commitInteraction()
        check(frame < 8, String(format: "400 units, 1,200 lines: %.1f ms for one step of a drag (goal: under 8)", frame))
        check(settle < 100, String(format: "%.0f ms to settle after a move (goal: 50)", settle))
    }
}
