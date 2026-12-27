import CoreGraphics
import Foundation

/// Link lines that are always visible (requirements/SPECIAL_LINK_DESIGN.md).
@MainActor func runLinkLineTests(_ check: (Bool, String) -> Void) {
    print("\n--- Testing 68: Link Words Follow the Units & Glow Follows the Crowd ---")
    func unit(_ font: CGFloat, _ x: CGFloat = 0, _ y: CGFloat = 0) -> NodeModel {
        NodeModel(label: "U", x: x, y: y, width: 80, height: 40, fontSize: font)
    }
    func size(_ a: CGFloat, _ b: CGFloat) -> CGFloat { LinkGeometry.labelFontSize(unit(a), unit(b)) }
    check([size(14, 14), size(12, 12), size(10, 10), size(8, 8)] == [11, 9.5, 8, 6.5], "Words are 0.8 of the unit's text (\([size(14, 14), size(12, 12), size(10, 10), size(8, 8)]))")
    check(size(8, 14) == 6.5 && size(14, 8) == 6.5, "The smaller unit decides, in both directions")
    check(size(40, 40) == 11 && size(6, 20) == 6, "Never above 11, never below 6")

    let large = GeometryMath.linkLabelSize(for: "belongs to", fontSize: 11), small = GeometryMath.linkLabelSize(for: "belongs to", fontSize: 6.5)
    check(large == GeometryMath.linkLabelSize(for: "belongs to") && small.width < large.width * 0.7 && small.height < large.height * 0.7, "The space around the words shrinks with them (\(large) → \(small))")
    let geometry = LinkGeometry(link: LinkModel(label: "belongs to", sourceNodeID: UUID(), targetNodeID: UUID()), source: unit(8), target: unit(14, 400))
    check(geometry.labelFontSize == 6.5 && geometry.labelRect(for: "belongs to").size == small, "Clicks, layout and export use the size that is drawn")

    // Glow
    let vm = CanvasViewModel()
    vm.document = DocumentModel(title: "Glow")
    let lone = vm.addNode(at: CGPoint(x: 2000, y: 2000), label: "Lone", width: 80, height: 40)
    let middle = vm.addNode(at: .zero, label: "Middle", width: 80, height: 40)
    let around = (0..<10).map { i -> UUID in
        let turn = CGFloat(i) / 10 * 2 * .pi
        return vm.addNode(at: CGPoint(x: 120 * cos(turn), y: 100 * sin(turn)), label: "N\(i)", width: 40, height: 20)
    }
    vm.selectNode(lone)
    check(vm.selectionCrowding == [lone: 0], "Nothing nearby: the calm glow (\(vm.selectionCrowding))")
    vm.selectNode(middle)
    let some = vm.selectionCrowding[middle] ?? -1
    check(some > 0.5 && some < 1, "Ten units nearby: stronger (\(some))")
    for id in around {
        let link = LinkModel(label: "", sourceNodeID: middle, targetNodeID: id)
        vm.document.links[link.id] = link; vm.document.linkOrder.append(link.id)
    }
    check(vm.selectionCrowding == [middle: 1], "Units and lines nearby: full strength, and never more")

    vm.beginInteraction()
    vm.document.nodes[middle]!.x += 3000
    check(vm.selectionCrowding == [middle: 1], "Not counted again while dragging")
    vm.commitInteraction()
    check((vm.selectionCrowding[middle] ?? 1) < 1, "Counted once more when the move is finished (\(vm.selectionCrowding[middle] ?? -1))")
    vm.selectedNodeIDs = []
    check(vm.selectionCrowding.isEmpty, "No selection, no glow")

    // An open box does not count what it holds
    let box = vm.addNode(at: CGPoint(x: -3000, y: 0), label: "Box", width: 400, height: 200, isContainer: true)
    for i in 0..<4 {
        let id = vm.addNode(at: CGPoint(x: -3100 + CGFloat(i) * 60, y: 20), label: "C\(i)", width: 40, height: 20)
        ContainmentEngine.dockNode(childID: id, into: box, in: &vm.document)
    }
    vm.selectNode(box)
    check(vm.selectionCrowding == [box: 0], "What a box holds does not make its own glow stronger (\(vm.selectionCrowding))")

    // Low cost: every unit of a map with 400 units and 1,200 lines selected at once
    var big = DocumentModel(title: "Big"), ids: [UUID] = []
    for i in 0..<400 { let n = unit(12, CGFloat(i % 20) * 130, CGFloat(i / 20) * 90); big.nodes[n.id] = n; big.nodeOrder.append(n.id); ids.append(n.id) }
    for i in 0..<1200 { let l = LinkModel(label: "", sourceNodeID: ids[i % 400], targetNodeID: ids[(i * 7 + 13) % 400]); big.links[l.id] = l; big.linkOrder.append(l.id) }
    let units = big.nodeOrder.compactMap { big.nodes[$0] }, lines = ContainmentEngine.visibleLinks(in: big)
    func time(_ chosen: Set<UUID>) -> Double {
        (0..<5).map { _ in let start = Date(); _ = Readability.crowding(around: chosen, units: units, lines: lines, in: big); return -start.timeIntervalSinceNow * 1000 }.min()!
    }
    let one = time([ids[210]]), all = time(Set(ids))
    check(one < 8 && all < 60, String(format: "One selected unit: %.2f ms, all 400: %.1f ms", one, all))

    loopTests(check)
}

@MainActor private func loopTests(_ check: (Bool, String) -> Void) {
    print("\n--- Testing 69: Loops: a Unit and Its Box, a Unit and Itself ---")
    let vm = CanvasViewModel()
    vm.document = DocumentModel(title: "Loops")
    let box = vm.addNode(at: CGPoint(x: 0, y: 0), label: "Shop", width: 500, height: 300, isContainer: true)
    func unit(_ x: CGFloat, _ y: CGFloat, in parent: UUID? = nil, width: CGFloat = 84, height: CGFloat = 40) -> UUID {
        let id = vm.addNode(at: CGPoint(x: x, y: y), label: "U", width: width, height: height)
        if let parent { ContainmentEngine.dockNode(childID: id, into: parent, in: &vm.document) }
        return id
    }
    func link(_ a: UUID, _ b: UUID, _ words: String = "") -> UUID {
        let link = LinkModel(label: words, sourceNodeID: a, targetNodeID: b)
        vm.document.links[link.id] = link; vm.document.linkOrder.append(link.id); vm.recomputeRenderLayers()
        return link.id
    }
    func shape(_ id: UUID) -> LinkGeometry { vm.displayedGeometry(of: vm.document.links[id]!)! }
    func rect(_ id: UUID) -> CGRect { vm.document.nodes[id]!.effectiveRect }
    func outside(_ g: LinkGeometry, _ r: CGRect) -> CGFloat { max(r.minX - g.midPoint.x, g.midPoint.x - r.maxX, g.midPoint.y - r.maxY) }

    let till = unit(-190, 0, in: box)
    let up = link(till, box, "reports to")
    var g = shape(up)
    check(g.isLoop && abs(g.end.x - rect(box).minX) < 0.5 && abs(g.start.x - rect(till).minX) < 1.5 && abs(outside(g, rect(box)) - 24) < 0.5, "Out through the nearest edge, 24 outside it, and back to that edge")
    check(!g.labelRect(for: "reports to").intersects(rect(box).insetBy(dx: 5, dy: 5)), "The words are outside the box")
    check(g.bezier.tangent(at: 1).x > 0 && abs(g.bezier.tangent(at: 1).y) < 0.1, "The arrow meets the edge head-on")

    // The case from the owner's map: a wide box inside a box, each middle inside the other
    let wide = vm.addNode(at: CGPoint(x: 20, y: 40), label: "Wide", width: 400, height: 180, isContainer: true)
    ContainmentEngine.dockNode(childID: wide, into: box, in: &vm.document)
    let nested = LinkGeometry(link: LinkModel(sourceNodeID: box, targetNodeID: wide), source: vm.document.nodes[box]!, target: vm.document.nodes[wide]!)
    check(rect(wide).contains(vm.document.nodes[box]!.center) && nested.isLoop && outside(nested, rect(box)) > 20, "A wide box inside a box: the larger one is the outer one, and the line leaves it")
    vm.document.nodes[wide] = nil; vm.document.nodeOrder.removeAll { $0 == wide }

    // Several loops
    let down = link(box, till, "pays"), third = link(till, box)
    let lines = [up, down, third].map { id in (0...32).map { shape(id).bezier.point(at: CGFloat($0) / 32) } }
    func touching(_ a: [CGPoint], _ b: [CGPoint]) -> Int { a.filter { p in b.contains { hypot($0.x - p.x, $0.y - p.y) < 5 } }.count }
    check(touching(lines[0], lines[1]) + touching(lines[0], lines[2]) + touching(lines[1], lines[2]) == 0, "Three loops of one unit do not run into each other")
    let words = [shape(up).labelRect(for: "reports to"), shape(down).labelRect(for: "pays")]
    check(!words[0].intersects(words[1]), "Nor do their words")
    let blocked = unit(rect(box).minX - 60, 0, width: 70, height: 260)
    vm.recomputeRenderLayers()
    check([up, down, third].allSatisfy { shape($0).midPoint.x > rect(box).minX }, "A unit beside the edge: the loops take another edge")
    check(vm.document.links.values.allSatisfy { $0.loop == nil }, "What LiteVUE chooses is not saved, so loops settle again after each change")
    vm.document.nodes[blocked] = nil; vm.document.nodeOrder.removeAll { $0 == blocked }

    // By hand
    for (place, side) in [(CGPoint(x: 300, y: 30), LoopSide.right), (CGPoint(x: -90, y: 230), .bottom), (CGPoint(x: -330, y: -5), .left)] {
        vm.beginInteraction(); vm.moveLinkLoop(id: up, turningAt: place); vm.commitInteraction()
        check(vm.document.links[up]!.loop?.side == side && shape(up).midPoint.distance(to: place) < 1, "The loop follows the pointer to \(side) (\(shape(up).midPoint))")
    }
    vm.moveLinkLoop(id: up, turningAt: CGPoint(x: 0, y: -400))
    check(vm.document.links[up]!.loop!.side != .top, "Never through the title")
    vm.undo()
    check(vm.document.links[up]!.loop?.side == .bottom, "Moving a loop is one undo step")
    let kept = vm.document.links[up]!.loop
    vm.beginInteraction(); vm.document.nodes[till]!.y += 60; vm.recomputeRenderLayers(); vm.commitInteraction()
    check(vm.document.links[up]!.loop == kept, "A loop laid by hand stays on its side when the unit moves")
    let file = try! DocumentModel.fromJSONData(vm.document.toJSONData())
    check(file.links[up]!.loop == kept && file == vm.document, "It is saved in the map")
    vm.straightenLink(id: up)
    check(vm.document.links[up]!.loop == nil, "Double-click on the handle gives it back to LiteVUE")
    vm.selectLink(up, exclusive: true)
    g = shape(up)
    let handle = g.curvatureHandlePoint(displayLabel: "reports to")
    check(vm.isControlHandle(at: handle) && !g.labelRect(for: "reports to").contains(handle) && !rect(box).contains(handle), "The round handle is beyond the words, outside the box")

    // A curve bent by hand before there were loops: drawn as a loop, the bend is kept for when the unit leaves the box
    vm.document.links[third]!.curvatureOffset = -24; vm.document.links[third]!.isCurvatureManual = true; vm.recomputeRenderLayers()
    check(shape(third).isLoop && vm.document.links[third]!.curvatureOffset == -24, "An old bend inside a box is drawn as a loop and not lost")
    vm.document.nodes[till]!.x += 2000; vm.document.nodes[till]!.parentID = nil; vm.recomputeRenderLayers()
    check(!shape(third).isLoop && shape(third).bezier.distance(to: shape(third).start.lerp(to: shape(third).end, t: 0.5)) > 5, "Outside the box the bend is back")

    // A unit and itself
    let own = unit(1000, 1000)
    vm.startConnecting(from: own, startPoint: CGPoint(x: 1000, y: 1000))
    vm.updateConnecting(to: CGPoint(x: 1010, y: 1000))
    check(vm.connectionTarget(at: CGPoint(x: 1010, y: 1000)) == nil, "A small movement on the unit makes no link")
    vm.updateConnecting(to: CGPoint(x: 1100, y: 1000)); vm.updateConnecting(to: CGPoint(x: 1010, y: 1000))
    check(vm.connectionTarget(at: CGPoint(x: 1010, y: 1000)) == own, "Out and back: the unit itself")
    vm.finishConnecting(to: own)
    let selfID = vm.document.linkOrder.last!
    vm.recomputeRenderLayers()
    g = shape(selfID)
    check(vm.document.links[selfID]!.targetNodeID == own && g.isLoop && abs(g.start.x - 1042) < 1.5 && abs(g.end.x - 1042) < 1.5, "A link to itself, drawn by hand (\(g.start) → \(g.end))")
    check(vm.hitTestLink(at: g.midPoint) == selfID, "It can be clicked")
    for shape in NodeShapeType.allCases {
        vm.document.nodes[own]!.shape = shape
        let node = vm.document.nodes[own]!
        for side in LoopSide.allCases {
            var model = vm.document.links[selfID]!; model.loop = LinkLoop(side: side)
            let g = LinkGeometry(link: model, source: node, target: node)
            let c = node.center, near = [g.start, g.end].allSatisfy { p in
                GeometryMath.contains(point: p.lerp(to: c, t: 0.04), in: node) && !GeometryMath.contains(point: p + (p - c) * 0.04, in: node)
            }
            check(near && !node.effectiveRect.contains(g.midPoint), "\(shape), \(side): both ends on the outline, the turn outside")
        }
    }

    // Map text
    let graph = MapLanguage.read("Till\nStaff\nTill -> Till : checks\nTill, Staff -> Till, Staff")
    check(graph.links.filter { $0.from == $0.to }.count == 1 && graph.links.first?.wording == "checks" && graph.report.contains { $0.contains("linked to itself") }, "A -> A is a link; within lists it stays ignored (\(graph.report))")
    check(MapLanguage.read("flowchart TD\nA[Till] -->|checks| A").links.count == 1, "The same in Mermaid")
    let drawn = MapUpdate(DocumentModel(title: "New"), with: "Till\nTill -> Till : checks").document
    check(drawn.links.count == 1 && ContainmentEngine.visibleLinks(in: drawn).count == 1, "It is drawn")
    let again = CanvasViewModel(); again.document = drawn
    check(MapLanguage.read(again.mapText).links.count == 1, "And written back")

    // Cost: 400 units in 20 boxes, 1,200 lines, 60 of them loops
    var big = DocumentModel(title: "Big"), kids: [UUID] = [], boxes: [UUID] = []
    for b in 0..<20 {
        let origin = CGPoint(x: CGFloat(b % 5) * 900, y: CGFloat(b / 5) * 600)
        let outer = NodeModel(label: "B", x: origin.x, y: origin.y, width: 760, height: 460, isContainer: true)
        big.nodes[outer.id] = outer; big.nodeOrder.append(outer.id); boxes.append(outer.id)
        for i in 0..<20 {
            var n = NodeModel(label: "N", x: origin.x + 20 + CGFloat(i % 5) * 145, y: origin.y + 60 + CGFloat(i / 5) * 95, width: 100, height: 44)
            n.parentID = outer.id; big.nodes[n.id] = n; big.nodeOrder.append(n.id); big.nodes[outer.id]!.childIDs.append(n.id); kids.append(n.id)
        }
    }
    func add(_ a: UUID, _ b: UUID) { let l = LinkModel(label: "to", sourceNodeID: a, targetNodeID: b); big.links[l.id] = l; big.linkOrder.append(l.id) }
    for i in 0..<1140 { add(kids[i % 400], kids[(i * 7 + 13) % 400]) }
    let plain = big
    for i in 0..<60 { add(kids[i * 6], boxes[i * 6 / 20]) }
    func time(_ map: DocumentModel) -> Double {
        (0..<3).map { _ in let start = Date(); _ = ContainmentEngine.visibleLinks(in: map); return -start.timeIntervalSinceNow * 1000 }.min()!
    }
    let without = time(plain), with = time(big)
    check(with < 300, String(format: "After a change, 60 loops among 1,200 lines: %.0f ms, without loops %.1f ms", with, without))
}
