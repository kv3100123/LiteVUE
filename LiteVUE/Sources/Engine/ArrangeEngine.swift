import Foundation
import CoreGraphics

/// Align, distribute, row/column and front/back ordering, after Tufts VUE's `ArrangeAction`s
/// (`Actions.java`: AlignTopEdges ... MakeColumn, BringToFront, SendToBack).
/// Pure functions on a document. Each moved node carries its whole subtree, and nodes that live inside
/// a container stay inside it (re-seated and the container refit), so arranging never breaks nesting.
public enum ArrangeEngine {
    public enum Alignment: CaseIterable, Sendable {
        case left, right, top, bottom, centerX, centerY
    }

    public enum Axis: Sendable {
        case horizontal, vertical
    }

    /// Gap between items in a row or column (VUE's arrange spacing, scaled to LiteVUE's tighter layout).
    public static let rowGap: CGFloat = 20

    /// Selected nodes without a selected ancestor: moving these moves everything selected exactly once.
    public static func roots(of ids: Set<UUID>, in document: DocumentModel) -> [UUID] {
        ids.filter { id in
            guard document.nodes[id] != nil else { return false }
            var current = document.nodes[id]?.parentID
            var guardCount = 0
            while let p = current, guardCount < 64 {
                if ids.contains(p) { return false }
                current = document.nodes[p]?.parentID
                guardCount += 1
            }
            return true
        }.sorted { $0.uuidString < $1.uuidString }
    }

    // MARK: Align

    /// Lines the selection up on the shared edge or center of its bounding box. Needs 2 or more nodes.
    public static func align(_ ids: Set<UUID>, _ alignment: Alignment, in document: inout DocumentModel) {
        let items = roots(of: ids, in: document)
        guard items.count >= 2, let bounds = bounds(of: items, in: document) else { return }
        for id in items {
            guard let r = document.nodes[id]?.effectiveRect else { continue }
            var target = r.origin
            switch alignment {
            case .left: target.x = bounds.minX
            case .right: target.x = bounds.maxX - r.width
            case .top: target.y = bounds.minY
            case .bottom: target.y = bounds.maxY - r.height
            case .centerX: target.x = bounds.midX - r.width / 2
            case .centerY: target.y = bounds.midY - r.height / 2
            }
            move(id, to: target, in: &document)
        }
        settle(items, in: &document)
    }

    // MARK: Distribute

    /// Equal gaps between the selection along an axis, keeping the two outermost nodes in place.
    /// Needs 3 or more nodes, as in VUE.
    public static func distribute(_ ids: Set<UUID>, along axis: Axis, in document: inout DocumentModel) {
        let items = roots(of: ids, in: document)
        guard items.count >= 3, let bounds = bounds(of: items, in: document) else { return }
        let sorted = items.sorted { a, b in
            let ra = document.nodes[a]!.effectiveRect, rb = document.nodes[b]!.effectiveRect
            return axis == .horizontal ? (ra.minX, ra.minY) < (rb.minX, rb.minY) : (ra.minY, ra.minX) < (rb.minY, rb.minX)
        }
        let total = sorted.reduce(CGFloat(0)) { sum, id in
            let r = document.nodes[id]!.effectiveRect
            return sum + (axis == .horizontal ? r.width : r.height)
        }
        let span = axis == .horizontal ? bounds.width : bounds.height
        let gap = (span - total) / CGFloat(sorted.count - 1)
        var cursor = axis == .horizontal ? bounds.minX : bounds.minY
        for id in sorted {
            let r = document.nodes[id]!.effectiveRect
            if axis == .horizontal {
                move(id, to: CGPoint(x: cursor, y: r.minY), in: &document)
                cursor += r.width + gap
            } else {
                move(id, to: CGPoint(x: r.minX, y: cursor), in: &document)
                cursor += r.height + gap
            }
        }
        settle(items, in: &document)
    }

    // MARK: Row / Column

    /// Lays the selection out side by side (row) or stacked (column) with a fixed gap, in their current
    /// reading order, centered on the selection's middle line. Needs 2 or more nodes.
    public static func arrange(_ ids: Set<UUID>, as axis: Axis, in document: inout DocumentModel) {
        let items = roots(of: ids, in: document)
        guard items.count >= 2, let bounds = bounds(of: items, in: document) else { return }
        let sorted = items.sorted { a, b in
            let ra = document.nodes[a]!.effectiveRect, rb = document.nodes[b]!.effectiveRect
            return axis == .horizontal ? (ra.minX, ra.minY) < (rb.minX, rb.minY) : (ra.minY, ra.minX) < (rb.minY, rb.minX)
        }
        var cursor = axis == .horizontal ? bounds.minX : bounds.minY
        for id in sorted {
            let r = document.nodes[id]!.effectiveRect
            if axis == .horizontal {
                move(id, to: CGPoint(x: cursor, y: bounds.midY - r.height / 2), in: &document)
                cursor += r.width + rowGap
            } else {
                move(id, to: CGPoint(x: bounds.midX - r.width / 2, y: cursor), in: &document)
                cursor += r.height + rowGap
            }
        }
        settle(items, in: &document)
    }

    // MARK: Front / Back

    /// Draws the nodes above (front) or below (back) their siblings. Top-level nodes reorder in
    /// `nodeOrder`; nested nodes reorder inside their container's `childIDs`. Relative order is kept.
    public static func reorder(_ ids: Set<UUID>, toFront: Bool, in document: inout DocumentModel) {
        let moving = Set(roots(of: ids, in: document))
        guard !moving.isEmpty else { return }
        func reordered(_ list: [UUID]) -> [UUID] {
            let picked = list.filter { moving.contains($0) }
            guard !picked.isEmpty else { return list }
            let rest = list.filter { !moving.contains($0) }
            return toFront ? rest + picked : picked + rest
        }
        document.nodeOrder = reordered(document.nodeOrder)
        let parents = Set(moving.compactMap { document.nodes[$0]?.parentID })
        for parentID in parents {
            guard var parent = document.nodes[parentID] else { continue }
            parent.childIDs = reordered(parent.childIDs)
            document.nodes[parentID] = parent
        }
    }

    // MARK: Helpers

    static func bounds(of ids: [UUID], in document: DocumentModel) -> CGRect? {
        let rects = ids.compactMap { document.nodes[$0]?.effectiveRect }
        guard let first = rects.first else { return nil }
        return rects.dropFirst().reduce(first) { $0.union($1) }
    }

    static func move(_ id: UUID, to origin: CGPoint, in document: inout DocumentModel) {
        guard let node = document.nodes[id] else { return }
        let delta = CGPoint(x: origin.x - node.x, y: origin.y - node.y)
        guard delta != .zero else { return }
        ContainmentEngine.translateHierarchy(rootID: id, delta: delta, in: &document)
    }

    /// Nodes that live in a container stay inside it; their containers grow to fit.
    static func settle(_ ids: [UUID], in document: inout DocumentModel) {
        var parents = Set<UUID>()
        for id in ids {
            guard let parentID = document.nodes[id]?.parentID else { continue }
            ContainmentEngine.ensureDomainEnclosure(childID: id, in: &document)
            parents.insert(parentID)
        }
        for parentID in parents {
            ContainmentEngine.refitContainerBounds(containerID: parentID, in: &document)
        }
    }
}
