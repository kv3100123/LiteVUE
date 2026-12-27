// LiteVUE UI harness: drives the real CanvasView with mouse events in an off-screen window,
// checks the model after every gesture and writes screenshots.
//
// Run: ./LiteVUE/Tests/UIHarness/run_ui_harness.sh   → LiteVUE/build/ui-harness/ (report.md + PNGs)
//
// Covers every resize handle (outward from three grab points, inward shrink), in-place moves and
// moves between levels, for concept/text-note leaves, shapes and boxes at nesting depth 0–3, at
// zoom 0.6, 1.0 and 1.6. Autosave is redirected to the output folder: the owner's recovery slot
// is never touched, and the window sits off-screen so it never takes focus.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Results

@MainActor var passCount = 0
@MainActor var failCount = 0
@MainActor var failures: [String] = []
@MainActor var groupTally: [String: (pass: Int, fail: Int)] = [:]
@MainActor var currentGroup = ""

@MainActor func check(_ cond: Bool, _ message: @autoclosure () -> String) {
    var tally = groupTally[currentGroup] ?? (0, 0)
    if cond {
        passCount += 1
        tally.pass += 1
    } else {
        failCount += 1
        tally.fail += 1
        if failures.count < 400 { failures.append("[\(currentGroup)] " + message()) }
    }
    groupTally[currentGroup] = tally
}

func near(_ a: CGRect, _ b: CGRect, _ tol: CGFloat = 0.75) -> Bool {
    abs(a.minX - b.minX) <= tol && abs(a.minY - b.minY) <= tol && abs(a.width - b.width) <= tol && abs(a.height - b.height) <= tol
}

func fmt(_ r: CGRect) -> String {
    String(format: "(%.1f, %.1f, %.1f×%.1f)", r.minX, r.minY, r.width, r.height)
}

// MARK: - Stage: an off-screen window hosting the real CanvasView

final class StageWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class Stage {
    static let size = CGSize(width: 1000, height: 760)
    static let trace = ProcessInfo.processInfo.environment["HARNESS_TRACE"] != nil
    let window: StageWindow
    let host: NSHostingView<AnyView>
    private(set) var vm = CanvasViewModel()
    private var clock = ProcessInfo.processInfo.systemUptime
    private var pressedView: NSView?
    var blockedPresses = 0
    /// Gestures after which a label editor was open although no double-click was made.
    var unexpectedEditors = 0

    init() {
        host = NSHostingView(rootView: AnyView(EmptyView()))
        window = StageWindow(contentRect: NSRect(origin: .zero, size: Stage.size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.acceptsMouseMovedEvents = true
        window.setFrameOrigin(NSPoint(x: -40000, y: -40000))
        window.orderFrontRegardless()
    }

    func load(_ model: CanvasViewModel) {
        vm = model
        model.viewportSize = Stage.size
        host.rootView = AnyView(CanvasView(viewModel: model).frame(width: Stage.size.width, height: Stage.size.height))
        pump(0.15)
    }

    func advanceClock(_ seconds: TimeInterval) { clock += seconds }

    func pump(_ seconds: TimeInterval = 0.006) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    private func windowPoint(_ p: CGPoint) -> NSPoint {
        let local = host.isFlipped ? p : CGPoint(x: p.x, y: host.bounds.height - p.y)
        return host.convert(local, to: nil)
    }

    /// `p` is in canvas-view points (top-left origin), the space CanvasView's gestures use.
    func send(_ type: NSEvent.EventType, _ p: CGPoint) {
        clock += 0.016
        let winPt = windowPoint(p)
        guard let ev = NSEvent.mouseEvent(with: type, location: winPt, modifierFlags: [], timestamp: clock,
                                          windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                          clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1) else { return }
        let inSuper = host.superview?.convert(winPt, from: nil) ?? winPt
        if Stage.trace { print("send \(type.rawValue) at \(p)"); fflush(stdout) }
        switch type {
        case .leftMouseDown:
            // Same dispatch as NSWindow: the hit view gets the press and keeps the drag.
            // AppKit text views run their own wait-for-the-real-mouse loop, so they are skipped (and reported).
            let hit = host.hitTest(inSuper) ?? host
            if hit is NSText || hit is NSTextField {
                blockedPresses += 1
                pressedView = nil
                return
            }
            pressedView = hit
            pressedView?.mouseDown(with: ev)
        case .leftMouseDragged:
            pressedView?.mouseDragged(with: ev)
        case .leftMouseUp:
            pressedView?.mouseUp(with: ev)
            pressedView = nil
        case .mouseMoved:
            (host.hitTest(inSuper) ?? host).mouseMoved(with: ev)
        default:
            break
        }
        pump()
    }

    func drag(from a: CGPoint, by d: CGPoint, steps: Int = 4) {
        // A human pause between gestures: presses 16 ms apart would read as double-clicks (label edit)
        clock += 1.0
        if vm.editingNodeID != nil || vm.editingLinkID != nil {
            unexpectedEditors += 1
            vm.editingNodeID = nil
            vm.editingLinkID = nil
            pump(0.03)
        }
        send(.leftMouseDown, a)
        for i in 1...steps {
            let f = CGFloat(i) / CGFloat(steps)
            send(.leftMouseDragged, CGPoint(x: a.x + d.x * f, y: a.y + d.y * f))
        }
        send(.leftMouseUp, CGPoint(x: a.x + d.x, y: a.y + d.y))
        pump(0.03)
    }

    func snapshot() -> CGImage? {
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep.cgImage
    }
}

// MARK: - Scenarios (every kind of node at every nesting depth)

enum TargetKind {
    case concept(NodeShapeType), note, conceptBox, noteBox

    var isBox: Bool {
        switch self {
        case .conceptBox, .noteBox: return true
        default: return false
        }
    }
}

struct Scenario {
    let name: String
    /// Enclosing boxes, outermost first (true = text-note box).
    let ancestors: [Bool]
    let target: TargetKind
}

let scenarios: [Scenario] = [
    Scenario(name: "L0 concept", ancestors: [], target: .concept(.roundedRect)),
    Scenario(name: "L0 ellipse", ancestors: [], target: .concept(.ellipse)),
    Scenario(name: "L0 diamond", ancestors: [], target: .concept(.diamond)),
    Scenario(name: "L0 capsule", ancestors: [], target: .concept(.capsule)),
    Scenario(name: "L0 rectangle", ancestors: [], target: .concept(.rectangle)),
    Scenario(name: "L0 text note", ancestors: [], target: .note),
    Scenario(name: "L0 concept box", ancestors: [], target: .conceptBox),
    Scenario(name: "L0 note box", ancestors: [], target: .noteBox),
    Scenario(name: "L1 concept", ancestors: [false], target: .concept(.roundedRect)),
    Scenario(name: "L1 text note", ancestors: [false], target: .note),
    Scenario(name: "L1 concept in note box", ancestors: [true], target: .concept(.roundedRect)),
    Scenario(name: "L1 concept box", ancestors: [false], target: .conceptBox),
    Scenario(name: "L1 note box", ancestors: [false], target: .noteBox),
    Scenario(name: "L2 concept", ancestors: [false, false], target: .concept(.roundedRect)),
    Scenario(name: "L2 text note", ancestors: [false, true], target: .note),
    Scenario(name: "L2 concept box", ancestors: [false, false], target: .conceptBox),
    Scenario(name: "L3 concept", ancestors: [false, false, false], target: .concept(.roundedRect)),
]

struct Built {
    let vm: CanvasViewModel
    let target: UUID
    let sibling: UUID
    let child: UUID?
    let ancestors: [UUID]
}

@MainActor func build(_ s: Scenario) -> Built {
    let vm = CanvasViewModel()
    vm.document = DocumentModel(title: s.name)
    let c = CGPoint(x: 700, y: 560)
    let n = s.ancestors.count
    var ancestors: [UUID] = []
    for (k, isNote) in s.ancestors.enumerated() {
        let level = CGFloat(n - 1 - k) // 0 = innermost
        let id = vm.addNode(at: CGPoint(x: c.x, y: c.y + 10 - CGFloat(k) * 0), label: isNote ? "Note box \(k + 1)" : "Box \(k + 1)",
                            shape: isNote ? .rectangle : .roundedRect,
                            width: 560 + level * 240, height: 400 + level * 200, isContainer: true, isTextNote: isNote)
        ancestors.append(id)
    }
    let tCenter = CGPoint(x: c.x - 70, y: c.y + 40)
    let target: UUID
    var child: UUID? = nil
    switch s.target {
    case .concept(let shape):
        target = vm.addNode(at: tCenter, label: "Target", shape: shape)
    case .note:
        target = vm.addNode(at: tCenter, label: "Target note", shape: .rectangle, isTextNote: true)
    case .conceptBox:
        target = vm.addNode(at: tCenter, label: "Target box", width: 240, height: 170, isContainer: true)
        child = vm.addNode(at: CGPoint(x: tCenter.x - 20, y: tCenter.y + 20), label: "Inner")
    case .noteBox:
        target = vm.addNode(at: tCenter, label: "Target note box", shape: .rectangle, width: 240, height: 190, isContainer: true, isTextNote: true)
        child = vm.addNode(at: CGPoint(x: tCenter.x - 20, y: tCenter.y + 40), label: "Inner")
    }
    let sibling = vm.addNode(at: CGPoint(x: c.x + 190, y: c.y + 40), label: "Sibling")

    for k in stride(from: 1, to: ancestors.count, by: 1) {
        ContainmentEngine.dockNode(childID: ancestors[k], into: ancestors[k - 1], in: &vm.document)
    }
    if let child { ContainmentEngine.dockNode(childID: child, into: target, in: &vm.document) }
    if let inner = ancestors.last {
        ContainmentEngine.dockNode(childID: target, into: inner, in: &vm.document)
        ContainmentEngine.dockNode(childID: sibling, into: inner, in: &vm.document)
    }
    vm.recomputeRenderLayers()
    return Built(vm: vm, target: target, sibling: sibling, child: child, ancestors: ancestors)
}

/// Center `id` in the viewport at zoom `z`.
@MainActor func frame(_ vm: CanvasViewModel, on id: UUID, zoom z: CGFloat) {
    vm.zoomScale = z
    let ctr = vm.document.nodes[id]!.center
    vm.panOffset = CGPoint(x: Stage.size.width / 2 - ctr.x * z, y: Stage.size.height / 2 - ctr.y * z)
}

func outward(_ h: ResizeHandlePosition) -> CGPoint {
    switch h {
    case .topLeft: return CGPoint(x: -1, y: -1)
    case .top: return CGPoint(x: 0, y: -1)
    case .topRight: return CGPoint(x: 1, y: -1)
    case .right: return CGPoint(x: 1, y: 0)
    case .bottomRight: return CGPoint(x: 1, y: 1)
    case .bottom: return CGPoint(x: 0, y: 1)
    case .bottomLeft: return CGPoint(x: -1, y: 1)
    case .left: return CGPoint(x: -1, y: 0)
    }
}

func shortName(_ h: ResizeHandlePosition) -> String {
    ["TL", "T", "TR", "R", "BR", "B", "BL", "L"][h.rawValue]
}

enum Grab: String, CaseIterable {
    case center, outer, inner

    /// Screen offset from the handle's center: outer = beyond the node edge, inner = inside it.
    func offset(_ h: ResizeHandlePosition) -> CGPoint {
        let o = outward(h)
        switch self {
        case .center: return .zero
        case .outer:
            // For edge handles also slide 6 pt along the edge: still on the 18 pt square
            return CGPoint(x: o.x == 0 ? 6 : o.x * 6, y: o.y == 0 ? 6 : o.y * 6)
        case .inner: return CGPoint(x: -o.x * 5, y: -o.y * 5)
        }
    }
}

// MARK: - Snapshot cells and sheets

struct Cell {
    let image: CGImage?
    let crop: CGRect          // view points
    let start: CGRect         // view points
    let expected: CGRect      // view points
    let grab: CGPoint         // view points
    let release: CGPoint      // view points
    let caption: String
    let ok: Bool
}

@MainActor func makeCell(_ stage: Stage, startCanvas: CGRect, expectedCanvas: CGRect, grab: CGPoint, release: CGPoint, caption: String, ok: Bool) -> Cell {
    let vm = stage.vm
    func toView(_ r: CGRect) -> CGRect {
        let o = vm.canvasToScreen(point: r.origin)
        return CGRect(x: o.x, y: o.y, width: r.width * vm.zoomScale, height: r.height * vm.zoomScale)
    }
    let s = toView(startCanvas), e = toView(expectedCanvas)
    let crop = s.union(e).insetBy(dx: -44, dy: -44)
    return Cell(image: stage.snapshot(), crop: crop, start: s, expected: e, grab: grab, release: release, caption: caption, ok: ok)
}

func writePNG(_ image: CGImage, to url: URL) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

@MainActor func writeSheet(_ cells: [Cell], title: String, columns: Int, to url: URL) {
    let cellW: CGFloat = 300, cellH: CGFloat = 230, captionH: CGFloat = 22, titleH: CGFloat = 34
    let rows = Int(ceil(Double(cells.count) / Double(columns)))
    let W = CGFloat(columns) * cellW, H = titleH + CGFloat(rows) * (cellH + captionH)
    let scale: CGFloat = 2
    guard let ctx = CGContext(data: nil, width: Int(W * scale), height: Int(H * scale), bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
    ctx.scaleBy(x: scale, y: scale)
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ns
    func flipY(_ y: CGFloat) -> CGFloat { H - y }
    (title as NSString).draw(at: NSPoint(x: 10, y: flipY(26)), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 15)])

    for (i, cell) in cells.enumerated() {
        let col = i % columns, row = i / columns
        let ox = CGFloat(col) * cellW, oy = titleH + CGFloat(row) * (cellH + captionH)
        // Fit the crop into the cell, keeping its aspect ratio
        let k = min((cellW - 8) / cell.crop.width, (cellH - 8) / cell.crop.height)
        let dw = cell.crop.width * k, dh = cell.crop.height * k
        let dx = ox + (cellW - dw) / 2, dy = oy + (cellH - dh) / 2
        func map(_ p: CGPoint) -> CGPoint { CGPoint(x: dx + (p.x - cell.crop.minX) * k, y: flipY(dy + (p.y - cell.crop.minY) * k)) }
        func mapRect(_ r: CGRect) -> CGRect {
            let a = map(r.origin), b = map(CGPoint(x: r.maxX, y: r.maxY))
            return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
        }
        ctx.saveGState()
        ctx.clip(to: CGRect(x: ox, y: flipY(oy + cellH), width: cellW, height: cellH))
        if let img = cell.image {
            let px = CGFloat(img.width) / Stage.size.width
            let pixelCrop = CGRect(x: cell.crop.minX * px, y: cell.crop.minY * px, width: cell.crop.width * px, height: cell.crop.height * px)
            if let sub = img.cropping(to: pixelCrop.integral) {
                ctx.draw(sub, in: CGRect(x: dx, y: flipY(dy + dh), width: dw, height: dh))
            }
        }
        ctx.setLineWidth(1.2)
        ctx.setLineDash(phase: 0, lengths: [4, 3])
        ctx.setStrokeColor(NSColor.gray.cgColor)
        ctx.stroke(mapRect(cell.start))
        ctx.setStrokeColor(NSColor.systemGreen.cgColor)
        ctx.stroke(mapRect(cell.expected))
        ctx.setLineDash(phase: 0, lengths: [])
        let g = map(cell.grab), r = map(cell.release)
        ctx.setStrokeColor(NSColor.systemOrange.cgColor)
        ctx.move(to: g); ctx.addLine(to: r); ctx.strokePath()
        ctx.setFillColor(NSColor.systemRed.cgColor)
        ctx.fillEllipse(in: CGRect(x: g.x - 3, y: g.y - 3, width: 6, height: 6))
        ctx.setFillColor(NSColor.systemBlue.cgColor)
        ctx.fillEllipse(in: CGRect(x: r.x - 3, y: r.y - 3, width: 6, height: 6))
        ctx.restoreGState()
        ctx.setStrokeColor(NSColor(white: 0.85, alpha: 1).cgColor)
        ctx.stroke(CGRect(x: ox + 0.5, y: flipY(oy + cellH + captionH) + 0.5, width: cellW - 1, height: cellH + captionH - 1))
        let color: NSColor = cell.ok ? .systemGreen : .systemRed
        ((cell.ok ? "✓ " : "✗ ") + cell.caption as NSString).draw(at: NSPoint(x: ox + 8, y: flipY(oy + cellH + 17)),
                                                               withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: color])
    }
    NSGraphicsContext.restoreGraphicsState()
    if let img = ctx.makeImage() { writePNG(img, to: url) }
}

// MARK: - Gesture cases

@MainActor func resizeCase(_ stage: Stage, _ b: Built, original: DocumentModel, zoom z: CGFloat,
                           handle h: ResizeHandlePosition, grab: Grab, inward: Bool, wantCell: Bool) -> Cell? {
    let vm = b.vm
    vm.document = original
    vm.recomputeRenderLayers()
    vm.selectNode(b.target, exclusive: true)
    stage.pump(0.03)

    let node = vm.document.nodes[b.target]!
    let start = node.rect
    let local = h.point(in: start.size)
    let handleView = vm.canvasToScreen(point: CGPoint(x: start.minX + local.x, y: start.minY + local.y))
    let off = grab.offset(h)
    let grabPt = CGPoint(x: handleView.x + off.x, y: handleView.y + off.y)
    let o = outward(h)
    let d: CGPoint
    if inward {
        let mag: CGFloat = node.isContainer ? 400 : 40
        d = CGPoint(x: -o.x * mag, y: -o.y * mag)
    } else {
        // Edge handles get a sideways wobble they must ignore
        d = CGPoint(x: o.x == 0 ? 7 : o.x * 24, y: o.y == 0 ? 7 : o.y * 24)
    }
    let siblingBefore = vm.document.nodes[b.sibling]!.rect
    let childBefore = b.child.flatMap { vm.document.nodes[$0]?.rect }
    let parentBefore = node.parentID
    // The handle that owns the grab point (where squares overlap on a small zoomed-out node, the corner)
    let owner = vm.resizeHandle(at: vm.screenToCanvas(point: grabPt))
    let acting = owner?.handle ?? h

    stage.drag(from: grabPt, by: d)

    let after = vm.document.nodes[b.target]!
    let tag = "\(shortName(h)) \(inward ? "in" : "out") grab=\(grab.rawValue) z=\(z)"
    let minW: CGFloat = node.isContainer ? 120 : 50, minH: CGFloat = node.isContainer ? 80 : 30
    var expected = acting.calculateNewRect(initialRect: start, delta: CGPoint(x: d.x / z, y: d.y / z), minWidth: minW, minHeight: minH)
    var ok = true
    func expect(_ cond: Bool, _ msg: String) { if !cond { ok = false }; check(cond, "\(tag): \(msg)") }
    expect(owner?.nodeID == b.target, "the grab point is on one of this node's handles")
    if grab == .center { expect(acting == h, "the handle's own center belongs to it (got \(acting))") }

    if inward && node.isContainer, let childBefore {
        // A box can only shrink to its contents: moved edges stop at the child, the opposite edges stay put
        let pad = LayoutConstants.containerPadding
        let header = ContainmentEngine.effectiveHeaderHeight(for: node)
        var minX = expected.minX, minY = expected.minY, maxX = expected.maxX, maxY = expected.maxY
        minX = min(minX, childBefore.minX - pad)
        minY = min(minY, childBefore.minY - pad - header)
        maxX = max(maxX, childBefore.maxX + pad)
        maxY = max(maxY, childBefore.maxY + pad)
        expected = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        if o.x != 0 { expect(abs((o.x < 0 ? after.rect.maxX : after.rect.minX) - (o.x < 0 ? start.maxX : start.minX)) <= 0.75, "opposite vertical edge stays put \(fmt(start)) → \(fmt(after.rect))") }
        if o.y != 0 { expect(abs((o.y < 0 ? after.rect.maxY : after.rect.minY) - (o.y < 0 ? start.maxY : start.minY)) <= 0.75, "opposite horizontal edge stays put \(fmt(start)) → \(fmt(after.rect))") }
        expect(after.rect.insetBy(dx: pad - 0.75, dy: pad - 0.75).contains(childBefore), "box still encloses its child")
    } else {
        expect(near(after.rect, expected), "rect \(fmt(after.rect)) expected \(fmt(expected)) from \(fmt(start))")
    }
    expect(after.parentID == parentBefore, "parent unchanged")
    expect(vm.selectedNodeIDs == [b.target], "selection stays on the node (no marquee), got \(vm.selectedNodeIDs.count)")
    expect(near(vm.document.nodes[b.sibling]!.rect, siblingBefore, 0.01), "sibling untouched")
    if let cid = b.child, let childBefore { expect(near(vm.document.nodes[cid]!.rect, childBefore, 0.01), "inner child untouched") }
    for a in b.ancestors {
        let ar = vm.document.nodes[a]!.rect
        expect(ar.insetBy(dx: -0.75, dy: -0.75).contains(after.rect), "ancestor still encloses the node")
    }
    guard wantCell else { return nil }
    return makeCell(stage, startCanvas: start, expectedCanvas: expected, grab: grabPt,
                    release: CGPoint(x: grabPt.x + d.x, y: grabPt.y + d.y), caption: "\(shortName(h)) \(inward ? "shrink" : "grow") (\(grab.rawValue))", ok: ok)
}

/// Where a press on `node` drags the whole node: a leaf anywhere, a box on its colored header band.
@MainActor func moveGrabPoint(_ vm: CanvasViewModel, _ node: NodeModel) -> CGPoint {
    let p: CGPoint
    if node.isContainer && !node.isCollapsed {
        // On the title, clear of the Top handle's square (at low zoom the band is thinner than that square)
        p = CGPoint(x: node.x + node.width * 0.3, y: node.y + ContainmentEngine.headerBandHeight(for: node) * 0.5)
    } else {
        p = node.center
    }
    return vm.canvasToScreen(point: p)
}

@MainActor func moveCase(_ stage: Stage, _ b: Built, original: DocumentModel, zoom z: CGFloat, wantCell: Bool) -> Cell? {
    let vm = b.vm
    vm.document = original
    vm.recomputeRenderLayers()
    vm.selectNode(b.target, exclusive: true)
    stage.pump(0.03)
    let node = vm.document.nodes[b.target]!
    let start = node.rect
    let grabPt = moveGrabPoint(vm, node)
    let d = CGPoint(x: 18, y: 14)
    check(vm.resizeHandle(at: vm.screenToCanvas(point: grabPt)) == nil, "move z=\(z): the grab point is not on a resize handle")
    let siblingBefore = vm.document.nodes[b.sibling]!.rect
    let childBefore = b.child.flatMap { vm.document.nodes[$0]?.rect }
    stage.drag(from: grabPt, by: d, steps: 15)
    let after = vm.document.nodes[b.target]!
    let expected = start.offsetBy(dx: d.x / z, dy: d.y / z)
    let tag = "move z=\(z)"
    var ok = true
    func expect(_ cond: Bool, _ msg: String) { if !cond { ok = false }; check(cond, "\(tag): \(msg)") }
    expect(near(after.rect, expected), "rect \(fmt(after.rect)) expected \(fmt(expected))")
    expect(after.parentID == node.parentID, "stays in its box (parent unchanged)")
    expect(after.fontSize == node.fontSize, "font unchanged")
    expect(near(vm.document.nodes[b.sibling]!.rect, siblingBefore, 0.01), "sibling untouched")
    if let cid = b.child, let childBefore {
        expect(near(vm.document.nodes[cid]!.rect, childBefore.offsetBy(dx: d.x / z, dy: d.y / z)), "inner child moves with its box")
    }
    guard wantCell else { return nil }
    return makeCell(stage, startCanvas: start, expectedCanvas: expected, grab: grabPt,
                    release: CGPoint(x: grabPt.x + d.x, y: grabPt.y + d.y), caption: "move in place", ok: ok)
}

// MARK: - Hit maps: what a press at each point around a corner does

enum HitKind { case resize, resizeOther, move, none }

@MainActor func hitMap(_ stage: Stage, _ b: Built, original: DocumentModel, handle h: ResizeHandlePosition, title: String, to url: URL) -> (inSquareResize: Int, inSquare: Int, farResize: Int, cursorMismatch: Int) {
    let vm = b.vm
    let range = stride(from: -14, through: 14, by: 2).map { CGFloat($0) }
    var grid: [[HitKind]] = []
    var inSquareResize = 0, inSquare = 0, farResize = 0, cursorMismatch = 0
    var cursorGrid: [[Bool]] = []
    for dy in range {
        var cursorRow: [Bool] = []
        var row: [HitKind] = []
        for dx in range {
            vm.document = original
            vm.recomputeRenderLayers()
            vm.selectNode(b.target, exclusive: true)
            stage.pump(0.012)
            let node = vm.document.nodes[b.target]!
            let local = h.point(in: node.rect.size)
            let hp = vm.canvasToScreen(point: CGPoint(x: node.x + local.x, y: node.y + local.y))
            let probe = CGPoint(x: hp.x + dx, y: hp.y + dy)
            // The canvas sets the resize cursor exactly where this returns a handle of this node
            let cursorHere = vm.resizeHandle(at: vm.screenToCanvas(point: probe)).map { $0.nodeID == b.target && $0.handle == h } ?? false
            cursorRow.append(cursorHere)
            stage.drag(from: probe, by: CGPoint(x: 5, y: 4), steps: 2)
            let a = vm.document.nodes[b.target]!
            let kind: HitKind
            let byThis = h.calculateNewRect(initialRect: node.rect, delta: CGPoint(x: 5 / vm.zoomScale, y: 4 / vm.zoomScale), minWidth: 50, minHeight: 30)
            if near(a.rect, byThis, 0.3) { kind = .resize }
            else if abs(a.width - node.width) > 0.5 || abs(a.height - node.height) > 0.5 { kind = .resizeOther }
            else if abs(a.x - node.x) > 0.5 || abs(a.y - node.y) > 0.5 { kind = .move }
            else { kind = .none }
            row.append(kind)
            if cursorHere != (kind == .resize) { cursorMismatch += 1 }
            if abs(dx) <= 8 && abs(dy) <= 8 { inSquare += 1; if kind == .resize { inSquareResize += 1 } }
            if (abs(dx) >= 12 || abs(dy) >= 12) && kind == .resize { farResize += 1 }
        }
        grid.append(row)
        cursorGrid.append(cursorRow)
    }
    // Draw: one 16 px square per probe; the handle's drawn 8×8 square and the node edges on top
    let cell: CGFloat = 16, n = CGFloat(range.count), pad: CGFloat = 30
    let W = n * cell + pad * 2, H = n * cell + pad * 2 + 40
    guard let ctx = CGContext(data: nil, width: Int(W * 2), height: Int(H * 2), bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 0, 0, 0) }
    ctx.scaleBy(x: 2, y: 2)
    ctx.setFillColor(NSColor.white.cgColor); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    func flipY(_ y: CGFloat) -> CGFloat { H - y }
    for (r, row) in grid.enumerated() {
        for (c, kind) in row.enumerated() {
            let color: NSColor = kind == .resize ? .systemGreen : (kind == .resizeOther ? .systemTeal : (kind == .move ? .systemBlue : NSColor(white: 0.9, alpha: 1)))
            ctx.setFillColor(color.withAlphaComponent(kind == .none ? 1 : 0.55).cgColor)
            ctx.fill(CGRect(x: pad + CGFloat(c) * cell, y: flipY(pad + 40 + CGFloat(r + 1) * cell), width: cell - 1, height: cell - 1))
        }
    }
    // Probe (dx, dy) sits at the center of its cell; offset 0 is the handle center
    func px(_ v: CGFloat) -> CGFloat { pad + (v + 14) / 2 * cell + cell / 2 }
    let o = outward(h)
    ctx.setStrokeColor(NSColor.black.cgColor); ctx.setLineWidth(1)
    // Node edges through the handle center (the node lies on the inward side)
    if o.x != 0 { ctx.move(to: CGPoint(x: px(0), y: flipY(pad + 40))); ctx.addLine(to: CGPoint(x: px(0), y: flipY(pad + 40 + n * cell))); ctx.strokePath() }
    if o.y != 0 { ctx.move(to: CGPoint(x: pad, y: flipY(px(0) + 40))); ctx.addLine(to: CGPoint(x: pad + n * cell, y: flipY(px(0) + 40))); ctx.strokePath() }
    // Purple outline: every probe where the resize cursor shows
    ctx.setStrokeColor(NSColor.systemPurple.cgColor); ctx.setLineWidth(2.5)
    for (r, row) in cursorGrid.enumerated() {
        for (c, on) in row.enumerated() where on {
            let x0 = pad + CGFloat(c) * cell, y0 = pad + 40 + CGFloat(r) * cell
            func on(_ rr: Int, _ cc: Int) -> Bool { rr >= 0 && rr < cursorGrid.count && cc >= 0 && cc < row.count && cursorGrid[rr][cc] }
            if !on(r - 1, c) { ctx.move(to: CGPoint(x: x0, y: flipY(y0))); ctx.addLine(to: CGPoint(x: x0 + cell, y: flipY(y0))) }
            if !on(r + 1, c) { ctx.move(to: CGPoint(x: x0, y: flipY(y0 + cell))); ctx.addLine(to: CGPoint(x: x0 + cell, y: flipY(y0 + cell))) }
            if !on(r, c - 1) { ctx.move(to: CGPoint(x: x0, y: flipY(y0))); ctx.addLine(to: CGPoint(x: x0, y: flipY(y0 + cell))) }
            if !on(r, c + 1) { ctx.move(to: CGPoint(x: x0 + cell, y: flipY(y0))); ctx.addLine(to: CGPoint(x: x0 + cell, y: flipY(y0 + cell))) }
        }
    }
    ctx.strokePath()
    ctx.setStrokeColor(NSColor.systemRed.cgColor); ctx.setLineWidth(2)
    let sq = 8 / 2 * cell / 1 // 8 pt square = 4 probe steps of 2 pt
    ctx.stroke(CGRect(x: px(0) - sq / 2, y: flipY(px(0) + 40 + sq / 2), width: sq, height: sq))
    let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ns
    (title as NSString).draw(at: NSPoint(x: 10, y: flipY(22)), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 12)])
    ("green = this handle resizes · teal = neighbouring handle · blue = moves node · grey = nothing · purple = this handle's resize cursor · red = drawn square" as NSString)
        .draw(at: NSPoint(x: 10, y: flipY(38)), withAttributes: [.font: NSFont.systemFont(ofSize: 9)])
    NSGraphicsContext.restoreGraphicsState()
    if let img = ctx.makeImage() { writePNG(img, to: url) }
    return (inSquareResize, inSquare, farResize, cursorMismatch)
}

// MARK: - Moves between levels

@MainActor func levelMoves(_ stage: Stage, outDir: URL) {
    currentGroup = "Moves between levels"
    var cells: [Cell] = []

    // a) Level-2 leaf out of its box into the empty part of the top box → parent becomes the top box
    do {
        let b = build(Scenario(name: "", ancestors: [false, false], target: .concept(.roundedRect)))
        frame(b.vm, on: b.ancestors[0], zoom: 0.7)
        stage.load(b.vm)
        let vm = b.vm
        vm.selectNode(b.target, exclusive: true); stage.pump(0.03)
        let node = vm.document.nodes[b.target]!, top = vm.document.nodes[b.ancestors[0]]!, mid = vm.document.nodes[b.ancestors[1]]!
        let dest = CGPoint(x: (top.x + mid.x) / 2, y: node.center.y)      // between the two box edges
        let g = vm.canvasToScreen(point: node.center), e = vm.canvasToScreen(point: dest)
        let start = node.rect
        stage.drag(from: g, by: CGPoint(x: e.x - g.x, y: e.y - g.y), steps: 6)
        let after = vm.document.nodes[b.target]!
        stage.pump(0.2)
        let midAfter = vm.document.nodes[b.ancestors[1]]!
        check(after.rect.maxX <= midAfter.x - LayoutConstants.containerPadding + 0.5,
              "L2 leaf let go in the margin left of its old box stays on that side (no jump across): \(fmt(after.rect))")
        check(vm.document.nodes[b.ancestors[0]]!.rect.insetBy(dx: -0.5, dy: -0.5).contains(after.rect), "the top box holds it")
        let ok = after.parentID == b.ancestors[0]
        check(ok, "L2 leaf dragged into the top box's empty area → parent is the top box (got \(after.parentID == b.ancestors[1] ? "old box" : "other"))")
        cells.append(makeCell(stage, startCanvas: start, expectedCanvas: after.rect, grab: g, release: e, caption: "L2 → L1 (out of its box)", ok: ok))
    }
    // b) Level-1 leaf out of the top box onto the empty canvas → top level
    do {
        let b = build(Scenario(name: "", ancestors: [false], target: .concept(.roundedRect)))
        frame(b.vm, on: b.ancestors[0], zoom: 0.7)
        stage.load(b.vm)
        let vm = b.vm
        vm.selectNode(b.target, exclusive: true); stage.pump(0.03)
        let node = vm.document.nodes[b.target]!, top = vm.document.nodes[b.ancestors[0]]!
        let dest = CGPoint(x: top.x - 90, y: node.center.y)
        let g = vm.canvasToScreen(point: node.center), e = vm.canvasToScreen(point: dest)
        let start = node.rect
        stage.drag(from: g, by: CGPoint(x: e.x - g.x, y: e.y - g.y), steps: 6)
        stage.pump(0.2)
        let after = vm.document.nodes[b.target]!
        let ok = after.parentID == nil
        check(ok, "L1 leaf dragged onto the empty canvas → top level")
        cells.append(makeCell(stage, startCanvas: start, expectedCanvas: after.rect, grab: g, release: e, caption: "L1 → L0 (onto canvas)", ok: ok))
    }
    // c) Top-level leaf dropped into a level-1 box → nested there, one font step smaller
    do {
        let b = build(Scenario(name: "", ancestors: [false], target: .conceptBox))
        let vm = b.vm
        let loose = vm.addNode(at: CGPoint(x: vm.document.nodes[b.ancestors[0]]!.x - 120, y: 560), label: "Loose")
        vm.recomputeRenderLayers()
        frame(vm, on: b.ancestors[0], zoom: 0.6)
        stage.load(vm)
        vm.selectNode(loose, exclusive: true); stage.pump(0.03)
        let node = vm.document.nodes[loose]!, box = vm.document.nodes[b.target]!
        let dest = CGPoint(x: box.x + box.width - 40, y: box.y + box.height - 30)
        let g = vm.canvasToScreen(point: node.center), e = vm.canvasToScreen(point: dest)
        let start = node.rect
        stage.drag(from: g, by: CGPoint(x: e.x - g.x, y: e.y - g.y), steps: 8)
        stage.pump(0.2)
        let after = vm.document.nodes[loose]!
        let boxAfter = vm.document.nodes[b.target]!
        let topAfter = vm.document.nodes[b.ancestors[0]]!
        check(boxAfter.rect.insetBy(dx: -0.5, dy: -0.5).contains(after.rect), "dropped node lies inside its new box \(fmt(after.rect)) in \(fmt(boxAfter.rect))")
        check(topAfter.rect.insetBy(dx: -0.5, dy: -0.5).contains(boxAfter.rect), "the new box still lies inside the top box")
        let ok = after.parentID == b.target && after.fontSize < node.fontSize
        check(ok, "Top-level leaf dropped into an L1 box → nested in it, font one step smaller (parent ok: \(after.parentID == b.target), font \(node.fontSize)→\(after.fontSize))")
        cells.append(makeCell(stage, startCanvas: start, expectedCanvas: after.rect, grab: g, release: e, caption: "L0 → L2 (into a nested box)", ok: ok))
    }
    // d) Level-1 box moved inside the top box keeps its parent and carries its child
    do {
        let b = build(Scenario(name: "", ancestors: [false], target: .noteBox))
        frame(b.vm, on: b.target, zoom: 1.0)
        stage.load(b.vm)
        _ = moveCase(stage, b, original: b.vm.document, zoom: 1.0, wantCell: false)
        let vm = b.vm
        let after = vm.document.nodes[b.target]!
        cells.append(makeCell(stage, startCanvas: after.rect.offsetBy(dx: -18, dy: -14), expectedCanvas: after.rect,
                              grab: .zero, release: .zero, caption: "L1 note box moved inside top box", ok: after.parentID == b.ancestors[0]))
    }
    writeSheet(cells, title: "Moves between levels (grey dashed = before, green dashed = after)", columns: 4, to: outDir.appendingPathComponent("moves-between-levels.png"))
}

// MARK: - Double-click guard (quick drags must not read as a double-click)

/// The round handle of a loop, pressed and dragged on the real canvas.
@MainActor func loopChecks(_ stage: Stage) {
    currentGroup = "Loops"
    for zoom in [1.0, 0.6, 1.6] as [CGFloat] {
        let vm = CanvasViewModel()
        vm.document = DocumentModel(title: "Loops")
        let box = vm.addNode(at: CGPoint(x: 0, y: 0), label: "Shop", width: 300, height: 180, isContainer: true)
        let till = vm.addNode(at: CGPoint(x: -70, y: 20), label: "Till", width: 84, height: 40)
        ContainmentEngine.dockNode(childID: till, into: box, in: &vm.document)
        let link = LinkModel(label: "", sourceNodeID: till, targetNodeID: box)
        vm.document.links[link.id] = link
        vm.document.linkOrder.append(link.id)
        stage.load(vm)
        vm.zoomScale = zoom // directly: such a small map cannot be zoomed out by hand
        vm.panOffset = CGPoint(x: Stage.size.width / 2, y: Stage.size.height / 2)
        vm.selectLink(link.id, exclusive: true)
        stage.pump(0.2)
        func shape() -> LinkGeometry { vm.displayedGeometry(of: vm.document.links[link.id]!)! }
        let r = vm.document.nodes[box]!.effectiveRect
        for (place, side) in [(CGPoint(x: r.maxX + 40, y: 30), LoopSide.right), (CGPoint(x: -40, y: r.maxY + 45), .bottom), (CGPoint(x: r.minX - 35, y: 10), .left)] {
            let from = shape().curvatureHandlePoint(displayLabel: "+ Label"), turn = shape().midPoint
            stage.drag(from: vm.canvasToScreen(point: from), by: CGPoint(x: (place.x - turn.x) * zoom, y: (place.y - turn.y) * zoom), steps: 8)
            let now = shape()
            check(vm.document.links[link.id]!.loop?.side == side && now.midPoint.distance(to: place) < 3, "zoom \(zoom): the loop follows the pointer to \(side): \(now.midPoint), expected \(place)")
            check(vm.selectedLinkIDs == [link.id] && vm.document.nodes[box]!.effectiveRect == r, "zoom \(zoom): the link stays selected and the box where it was")
        }
        vm.undo(); vm.undo(); vm.undo()
        check(vm.document.links[link.id]!.loop == nil, "zoom \(zoom): three drags are three undo steps")
    }
}

/// The handles of a selected link answer also where a unit covers the middle of the line.
@MainActor func coveredHandleChecks(_ stage: Stage) {
    currentGroup = "Covered handle"
    for zoom in [1.0, 0.6, 1.6] as [CGFloat] {
        let vm = CanvasViewModel()
        vm.document = DocumentModel(title: "Covered")
        let a = vm.addNode(at: CGPoint(x: -240, y: 0), label: "A", width: 80, height: 50)
        let b = vm.addNode(at: CGPoint(x: 240, y: 0), label: "B", width: 80, height: 50)
        let note = vm.addTextbox(at: CGPoint(x: 0, y: 0), text: "A note that lies over the middle of the line", width: 180, height: 130)
        let link = LinkModel(label: "", sourceNodeID: a, targetNodeID: b)
        vm.document.links[link.id] = link
        vm.document.linkOrder.append(link.id)
        stage.load(vm)
        vm.zoomScale = zoom
        vm.panOffset = CGPoint(x: Stage.size.width / 2, y: Stage.size.height / 2)
        vm.selectLink(link.id, exclusive: true)
        stage.pump(0.2)
        func shape() -> LinkGeometry { vm.displayedGeometry(of: vm.document.links[link.id]!)! }
        let place = vm.document.nodes[note]!.effectiveRect
        let before = shape().midPoint
        stage.drag(from: vm.canvasToScreen(point: shape().curvatureHandlePoint(displayLabel: "+ Label")), by: CGPoint(x: 0, y: 90 * zoom), steps: 8)
        check(abs(shape().midPoint.y - before.y - 90) < 8, "zoom \(zoom): the round handle bends a line under a note: \(shape().midPoint)")
        check(vm.document.links[link.id]!.isCurvatureManual && vm.selectedLinkIDs == [link.id], "zoom \(zoom): the curve counts as shaped by hand, the link stays selected")
        check(vm.document.nodes[note]!.effectiveRect == place && vm.selectedNodeIDs.isEmpty, "zoom \(zoom): the note is neither moved nor selected")
        vm.undo()
        check(shape().midPoint == before, "zoom \(zoom): one undo step")
        vm.selectLink(link.id, exclusive: true)
        stage.pump(0.6)
        let words = vm.canvasToScreen(point: shape().labelPoint)
        stage.send(.leftMouseDown, words); stage.send(.leftMouseUp, words)
        stage.pump(0.3)
        check(vm.editingLinkID == link.id && vm.selectedLinkIDs == [link.id], "zoom \(zoom): “+ Label” over a note starts the words of the link")
        vm.editingLinkID = nil
        stage.pump(0.6)
        let far = vm.canvasToScreen(point: CGPoint(x: -75, y: 50))
        stage.send(.leftMouseDown, far); stage.send(.leftMouseUp, far)
        stage.pump(0.3)
        check(vm.selectedNodeIDs == [note], "zoom \(zoom): a click beside the handles still selects the note")
    }
}

/// A unit dropped on a line: the line finds a new way when the mouse is released, in the same undo step.
@MainActor func settleChecks(_ stage: Stage) {
    currentGroup = "Lines settle"
    for zoom in [1.0, 0.6] as [CGFloat] {
        let vm = CanvasViewModel()
        vm.document = DocumentModel(title: "Settle")
        let a = vm.addNode(at: CGPoint(x: -260, y: 0), label: "A", width: 80, height: 50)
        let b = vm.addNode(at: CGPoint(x: 260, y: 0), label: "B", width: 80, height: 50)
        let mover = vm.addNode(at: CGPoint(x: 0, y: 160), label: "Mover", width: 120, height: 60)
        let link = LinkModel(label: "", sourceNodeID: a, targetNodeID: b)
        vm.document.links[link.id] = link
        vm.document.linkOrder.append(link.id)
        vm.clearSelection()
        stage.load(vm)
        vm.zoomScale = zoom
        vm.panOffset = CGPoint(x: Stage.size.width / 2, y: Stage.size.height / 2)
        stage.pump(0.2)
        let before = vm.document
        stage.drag(from: vm.canvasToScreen(point: CGPoint(x: 0, y: 160)), by: CGPoint(x: 0, y: -160 * zoom), steps: 10)
        stage.pump(0.2)
        let rect = vm.document.nodes[mover]!.effectiveRect, curve = vm.displayedGeometry(of: vm.document.links[link.id]!)!.bezier
        check(abs(rect.midY) < 4, "zoom \(zoom): the unit was dropped on the line (\(rect))")
        check(!(0...60).contains { rect.contains(curve.point(at: CGFloat($0) / 60)) }, "zoom \(zoom): the line goes around it after letting go")
        vm.undo()
        check(vm.document == before, "zoom \(zoom): one undo step brings back the unit and the line")
    }
}

@MainActor func doubleClickChecks(_ stage: Stage) {
    currentGroup = "Double-click guard"
    func trial(_ label: String, expectNode: Bool, _ body: (CanvasViewModel, CGPoint) -> Void) {
        let vm = CanvasViewModel()
        stage.load(vm)
        stage.pump(1.0) // real pause: the canvas times double-clicks by arrival time
        body(vm, CGPoint(x: 300, y: 300))
        stage.pump(0.3)
        let made = vm.document.nodes.count > 0
        check(made == expectNode, "\(label): node created = \(made), expected \(expectNode)")
    }
    func click(_ p: CGPoint) { stage.send(.leftMouseDown, p); stage.send(.leftMouseUp, p) }
    func quickDrag(_ p: CGPoint) {
        stage.send(.leftMouseDown, p)
        for i in 1...4 { stage.send(.leftMouseDragged, CGPoint(x: p.x + 6 * CGFloat(i), y: p.y)) }
        stage.send(.leftMouseUp, CGPoint(x: p.x + 24, y: p.y))
    }
    trial("drag then quick click on empty canvas", expectNode: false) { _, p in quickDrag(p); click(p) }
    trial("click then quick drag on empty canvas", expectNode: false) { _, p in click(p); quickDrag(p) }
    trial("two quick drags on empty canvas", expectNode: false) { _, p in quickDrag(p); quickDrag(p) }
    trial("two clicks in place (a real double-click) still creates a node", expectNode: true) { _, p in click(p); click(p) }

    // Two quick moves of a node must not open its label editor
    let b = build(scenarios[0])
    frame(b.vm, on: b.target, zoom: 1)
    stage.load(b.vm)
    stage.pump(1.0)
    let c = b.vm.canvasToScreen(point: b.vm.document.nodes[b.target]!.center)
    quickDrag(c); quickDrag(CGPoint(x: c.x + 24, y: c.y))
    stage.pump(0.3)
    check(b.vm.editingNodeID == nil, "two quick moves of a node do not open its label editor")

    // A real double-click on the label text (or note text / box title) still opens the editor
    for idx in [0, 5, 6, 7] { // concept, text note, concept box, note box
        let s = scenarios[idx]
        let bb = build(s)
        frame(bb.vm, on: bb.target, zoom: 1)
        stage.load(bb.vm)
        stage.pump(1.0)
        let n = bb.vm.document.nodes[bb.target]!
        let onText: CGPoint = n.isContainer
            ? CGPoint(x: n.x + 40, y: n.y + 14)              // on the box title / first note line
            : (n.isTextNote ? CGPoint(x: n.x + 30, y: n.y + 14) : n.center)
        let p = bb.vm.canvasToScreen(point: onText)
        click(p); click(p)
        stage.pump(0.3)
        check(bb.vm.editingNodeID == bb.target, "double-click on the text of \(s.name) opens its label editor")
        bb.vm.editingNodeID = nil
        stage.pump(0.1)
    }
}

// MARK: - Main

@main
struct UIHarness {
    @MainActor static func main() {
        let args = CommandLine.arguments
        let outDir = URL(fileURLWithPath: args.count > 1 ? args[1] : "build/ui-harness", isDirectory: true)
        let label = args.count > 2 ? args[2] : "run"
        let sheetDir = outDir.appendingPathComponent(label, isDirectory: true)
        try? FileManager.default.createDirectory(at: sheetDir, withIntermediateDirectories: true)
        // Never write the owner's recovery slot
        CanvasViewModel.autosaveDirectoryOverride = outDir.appendingPathComponent("autosave-sandbox", isDirectory: true)

        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let stage = Stage()
        let t0 = Date()

        // Probe: does the off-screen stage deliver gestures at all?
        do {
            let b = build(scenarios[6]) // L0 concept box: its handles are not clipped by any node drag area
            frame(b.vm, on: b.target, zoom: 1)
            stage.load(b.vm)
            currentGroup = "Probe"
            _ = resizeCase(stage, b, original: b.vm.document, zoom: 1, handle: .bottomRight, grab: .center, inward: false, wantCell: false)
            if ProcessInfo.processInfo.environment["HARNESS_PROBE_ONLY"] != nil { print("probe done: pass \(passCount) fail \(failCount)"); for f in failures { print(f) }; exit(0) }
            if failCount > 0 {
                print("PROBE FAILED: the stage did not deliver a handle drag; results below would be meaningless.")
                for f in failures { print("  " + f) }
                exit(2)
            }
        }

        var report = "# UI harness — \(label)\n\nReal CanvasView, synthetic mouse events, off-screen window. Each check is one model assertion after a gesture.\n\n"
        var hitLines: [String] = []

        let only = ProcessInfo.processInfo.environment["HARNESS_ONLY"]?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        for s in scenarios where only.map({ $0.contains { s.name.contains($0) } }) ?? true {
            for z in [1.0, 0.6, 1.6] as [CGFloat] {
                currentGroup = s.name
                if Stage.trace { print("== \(s.name) z=\(z)"); fflush(stdout) }
                let b = build(s)
                frame(b.vm, on: b.target, zoom: z)
                stage.load(b.vm)
                let original = b.vm.document
                var cells: [Cell] = []
                let grabs: [Grab] = z == 1.0 ? Grab.allCases : [.center, .outer]
                for h in ResizeHandlePosition.allCases {
                    for g in grabs {
                        if let c = resizeCase(stage, b, original: original, zoom: z, handle: h, grab: g, inward: false, wantCell: z == 1.0 && g == .outer) { cells.append(c) }
                    }
                    if z == 1.0, let c = resizeCase(stage, b, original: original, zoom: z, handle: h, grab: .center, inward: true, wantCell: true) {
                        cells.append(c)
                    }
                }
                if let c = moveCase(stage, b, original: original, zoom: z, wantCell: z == 1.0) { cells.append(c) }
                if z == 1.0 {
                    let file = s.name.replacingOccurrences(of: " ", with: "-") + ".png"
                    writeSheet(cells, title: "\(s.name) — zoom 100% — grey dashed = before, green dashed = expected, red→blue = drag", columns: 4,
                               to: sheetDir.appendingPathComponent(file))
                    if ["L0 concept", "L0 text note", "L0 concept box", "L2 concept"].contains(s.name) {
                        for h in [ResizeHandlePosition.topLeft, .topRight, .bottomRight] {
                            let name = "hitmap-" + s.name.replacingOccurrences(of: " ", with: "-") + "-\(shortName(h)).png"
                            let r = hitMap(stage, b, original: original, handle: h, title: "\(s.name) · \(shortName(h)) corner · \(label)",
                                           to: sheetDir.appendingPathComponent(name))
                            hitLines.append("| \(s.name) | \(shortName(h)) | \(r.inSquareResize)/\(r.inSquare) | \(r.farResize) | \(r.cursorMismatch) |")
                            check(r.inSquareResize == r.inSquare, "\(shortName(h)) corner: a press anywhere within ±8 pt of the handle resizes (\(r.inSquareResize)/\(r.inSquare))")
                            check(r.farResize == 0, "\(shortName(h)) corner: no press 12 pt or more away resizes (\(r.farResize))")
                            check(r.cursorMismatch == 0, "\(shortName(h)) corner: resize cursor area equals press area (\(r.cursorMismatch) probes differ)")
                        }
                    }
                }
            }
        }
        if only == nil || only!.contains("levels") {
            levelMoves(stage, outDir: sheetDir)
        }
        if only == nil || only!.contains("loops") {
            loopChecks(stage)
        }
        if only == nil || only!.contains("handles") {
            coveredHandleChecks(stage)
            settleChecks(stage)
        }
        if only == nil || only!.contains("double click") {
            doubleClickChecks(stage)
        }

        currentGroup = "Whole run"
        check(stage.blockedPresses == 0, "No press landed in an open text editor (\(stage.blockedPresses) did)")
        check(stage.unexpectedEditors == 0, "No gesture left a label editor open (\(stage.unexpectedEditors) did)")
        report += "**Result: \(passCount) passed, \(failCount) failed** (\(String(format: "%.0f", Date().timeIntervalSince(t0))) s)\n\n"
        report += "| Scenario | Passed | Failed |\n| :--- | ---: | ---: |\n"
        for key in groupTally.keys.sorted() { report += "| \(key) | \(groupTally[key]!.pass) | \(groupTally[key]!.fail) |\n" }
        report += "\n## Hit maps (probes every 2 pt within ±14 pt of the corner)\n\n| Scenario | Corner | Resizes within ±8 pt of handle center | Resizes ≥ 12 pt away | Cursor ≠ press (probes) |\n| :--- | :--- | ---: | ---: | ---: |\n"
        report += hitLines.joined(separator: "\n") + "\n"
        if !failures.isEmpty {
            report += "\n## Failures (first \(failures.count))\n\n" + failures.map { "- " + $0 }.joined(separator: "\n") + "\n"
        }
        try? report.write(to: sheetDir.appendingPathComponent("report.md"), atomically: true, encoding: .utf8)
        print(report)
        exit(failCount == 0 ? 0 : 1)
    }
}
