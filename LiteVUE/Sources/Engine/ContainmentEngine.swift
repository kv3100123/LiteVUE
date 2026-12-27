import Foundation
import CoreGraphics

public struct ContainmentEngine {
    /// Docks a child node into a container node
    public static func dockNode(
        childID: UUID,
        into containerID: UUID,
        in document: inout DocumentModel
    ) {
        guard childID != containerID else { return }
        guard var child = document.nodes[childID],
              var container = document.nodes[containerID] else { return }

        // Prevent circular containment
        if isAncestor(potentialAncestorID: childID, of: containerID, in: document) {
            return
        }

        // If previously docked elsewhere, undock first
        if let oldParentID = child.parentID, oldParentID != containerID {
            undockNode(childID: childID, in: &document)
            // Re-fetch updated container
            if let fresh = document.nodes[containerID] { container = fresh }
        }

        child.parentID = containerID
        if !container.childIDs.contains(childID) {
            container.childIDs.append(childID)
        }
        container.isContainer = true

        document.nodes[childID] = child
        document.nodes[containerID] = container

        // Ensure child is placed fully inside container content area without straddling headers or sibling containers
        ensureDomainEnclosure(childID: childID, in: &document)

        // Auto-fit container bounding box around newly added child
        refitContainerBounds(containerID: containerID, in: &document)

        // Nesting step: the docked subtree's text goes at least one level below its new container
        applyNestingFonts(rootID: childID, in: &document)
    }

    /// Computes the exact vertical position of the hairline divider separating the note text header from the bottom child shelf.
    /// In NodeView.swift, the text note header has 6.0pt top padding, actual measured text lines, and 5.0pt padding before the divider line.
    public static func textNoteHeaderDividerY(for container: NodeModel) -> CGFloat {
        let textH = GeometryMath.textNoteMeasuredTextHeight(for: container.label, fontSize: container.fontSize, width: container.width)
        return 6.0 + textH + 5.0
    }

    /// Height of an expanded container's header: the band drawn in the node's own color and the only part
    /// that drags the whole box (the lighter body below is where children live). One source for hit-testing
    /// (`CanvasViewModel.isDraggableNode`), drawing (`NodeView`) and export (`ExportEngine`).
    public static func headerBandHeight(for container: NodeModel) -> CGFloat {
        if container.isTextNote && container.shape == .rectangle {
            return min(textNoteHeaderDividerY(for: container), max(28.0, container.height - 24.0))
        }
        return min(conceptHeaderHeight(for: container), max(LayoutConstants.containerHeaderHeight, container.height - 20.0))
    }

    /// Title band of a concept container: the title's lines plus 4 pt above and below, centered in the band.
    /// The only formula for it: hit-testing, drawing, export, resizing and layout all come here.
    public static func conceptHeaderHeight(for container: NodeModel, minimum: CGFloat = LayoutConstants.containerHeaderHeight) -> CGFloat {
        let lines = CGFloat(container.label.components(separatedBy: "\n").count)
        return max(minimum, ceil(lines * container.fontSize * 1.25) + 8.0)
    }

    /// Computes the effective top header / note content height for a container.
    /// For standard concept containers, returns the header bar height.
    /// For text note containers, returns the full measured height of the note memo body + divider spacing.
    public static func effectiveHeaderHeight(for container: NodeModel, baseHeaderHeight: CGFloat = LayoutConstants.containerHeaderHeight) -> CGFloat {
        if container.isTextNote && container.shape == .rectangle {
            // Track the actual visible hairline divider (6pt top + measured text + 5pt + 1pt divider)
            // rather than the 50pt standalone note floor, so short notes don't leave a dead zone below the header.
            let dividerY = textNoteHeaderDividerY(for: container)
            return max(baseHeaderHeight, ceil(dividerY) + 1.0)
        } else {
            return conceptHeaderHeight(for: container, minimum: baseHeaderHeight)
        }
    }

    /// Enforces that a child node is positioned fully inside its assigned container's domain
    /// and does not straddle container headers, outer borders, or sibling child containers.
    /// If the child has associate nested nodes, all descendants are translated accordingly.
    public static func ensureDomainEnclosure(
        childID: UUID,
        in document: inout DocumentModel,
        padding: CGFloat = LayoutConstants.containerPadding,
        headerHeight: CGFloat = LayoutConstants.containerHeaderHeight
    ) {
        guard var child = document.nodes[childID],
              let parentID = child.parentID,
              let parent = document.nodes[parentID],
              !parent.isCollapsed else { return }

        let originalX = child.x
        let originalY = child.y
        var targetX = child.x
        var targetY = child.y

        // 1. Clamping to container interior content bounds (strictly below header / note body and within padding)
        let actualHeaderH = effectiveHeaderHeight(for: parent, baseHeaderHeight: headerHeight)
        let minInteriorX = parent.x + padding
        let minInteriorY = parent.y + actualHeaderH + padding

        if targetX < minInteriorX {
            targetX = minInteriorX
        }
        if targetY < minInteriorY {
            targetY = minInteriorY
        }

        let initialDelta = CGPoint(x: targetX - originalX, y: targetY - originalY)
        if initialDelta != .zero {
            if child.childIDs.isEmpty {
                child.x = targetX
                child.y = targetY
                document.nodes[childID] = child
            } else {
                // If child is a container with nested nodes, translate all associated nodes accordingly
                translateHierarchy(rootID: childID, delta: initialDelta, in: &document)
                if let updated = document.nodes[childID] { child = updated }
            }
        }

        // 2. Prevent child from straddling or penetrating any sibling child container within the same parent
        for siblingID in parent.childIDs {
            guard siblingID != childID,
                  let sibling = document.nodes[siblingID],
                  sibling.isContainer else { continue }

            let childRect = CGRect(x: child.x, y: child.y, width: child.width, height: child.height)
            let sibRect = sibling.effectiveRect

            if childRect.intersects(sibRect) {
                let startX = child.x
                let startY = child.y

                // Sibling container collision: move the child the shortest way off the sibling (12 pt clear),
                // on the side where it was dropped. The parent grows to fit (every caller refits it), so a node
                // let go in the narrow margin beside a box stays there instead of jumping to the box's far side.
                let candidates = [
                    CGPoint(x: sibRect.minX - padding - child.width, y: startY), // left of the sibling
                    CGPoint(x: sibRect.maxX + padding, y: startY),               // right
                    CGPoint(x: startX, y: sibRect.minY - padding - child.height), // above
                    CGPoint(x: startX, y: sibRect.maxY + padding)                 // below
                ]
                let nearest = candidates.min { a, b in
                    hypot(a.x - startX, a.y - startY) < hypot(b.x - startX, b.y - startY)
                } ?? CGPoint(x: startX, y: startY)
                let newX = nearest.x
                let newY = nearest.y

                let sibDelta = CGPoint(x: newX - startX, y: newY - startY)
                if sibDelta != .zero {
                    if child.childIDs.isEmpty {
                        child.x = newX
                        child.y = newY
                        document.nodes[childID] = child
                    } else {
                        // Translate entire nested hierarchy
                        translateHierarchy(rootID: childID, delta: sibDelta, in: &document)
                        if let updated = document.nodes[childID] { child = updated }
                    }
                }
            }
        }

        document.nodes[childID] = child
    }

    /// Undocks a child node from its parent
    public static func undockNode(
        childID: UUID,
        in document: inout DocumentModel
    ) {
        guard var child = document.nodes[childID],
              let parentID = child.parentID,
              var parent = document.nodes[parentID] else { return }

        child.parentID = nil
        parent.childIDs.removeAll { $0 == childID }
        if parent.childIDs.isEmpty {
            parent.isContainer = false
        }

        document.nodes[childID] = child
        document.nodes[parentID] = parent

        // Back at the top level, the subtree's own font choices return
        applyNestingFonts(rootID: childID, in: &document)
    }

    /// Recursively translates a container and all its descendants by delta
    public static func translateHierarchy(
        rootID: UUID,
        delta: CGPoint,
        in document: inout DocumentModel
    ) {
        guard var node = document.nodes[rootID] else { return }
        node.x += delta.x
        node.y += delta.y
        document.nodes[rootID] = node

        for childID in node.childIDs {
            translateHierarchy(rootID: childID, delta: delta, in: &document)
        }
    }

    /// Re-fits container bounds to enclose all its child nodes with compact padding
    public static func refitContainerBounds(
        containerID: UUID,
        padding: CGFloat = LayoutConstants.containerPadding,
        headerHeight: CGFloat = LayoutConstants.containerHeaderHeight,
        in document: inout DocumentModel
    ) {
        guard var container = document.nodes[containerID],
              !container.childIDs.isEmpty,
              !container.isCollapsed else { return }

        var minX: CGFloat = .greatestFiniteMagnitude
        var minY: CGFloat = .greatestFiniteMagnitude
        var maxX: CGFloat = -.greatestFiniteMagnitude
        var maxY: CGFloat = -.greatestFiniteMagnitude

        for childID in container.childIDs {
            guard let child = document.nodes[childID] else { continue }
            minX = min(minX, child.x)
            minY = min(minY, child.y)
            maxX = max(maxX, child.effectiveRect.maxX)
            maxY = max(maxY, child.effectiveRect.maxY)
        }

        guard minX < maxX && minY < maxY else { return }

        let actualHeaderH = effectiveHeaderHeight(for: container, baseHeaderHeight: headerHeight)
        let targetRect = CGRect(
            x: minX - padding,
            y: minY - padding - actualHeaderH,
            width: (maxX - minX) + padding * 2.0,
            height: (maxY - minY) + padding * 2.0 + actualHeaderH
        )

        // Expand container if needed to envelope children, and wide enough that the header title never wraps mid-word
        let newX = min(container.x, targetRect.minX)
        let newY = min(container.y, targetRect.minY)
        let newMaxX = max(container.x + container.width, targetRect.maxX, newX + headerMinimumWidth(for: container))
        let newMaxY = max(container.y + container.height, targetRect.maxY)

        container.x = newX
        container.y = newY
        container.width = newMaxX - newX
        container.height = newMaxY - newY

        document.nodes[containerID] = container

        // If this container itself has a parent, propagate upwards
        if let grandParentID = container.parentID {
            refitContainerBounds(containerID: grandParentID, padding: padding, headerHeight: headerHeight, in: &document)
        }
    }

    /// Computes the minimum enclosing width and height required to house all children and header without squeezing
    public static func minimumContentBounds(
        for containerID: UUID,
        padding: CGFloat = LayoutConstants.containerPadding,
        headerHeight: CGFloat = LayoutConstants.containerHeaderHeight,
        in document: DocumentModel
    ) -> (minWidth: CGFloat, minHeight: CGFloat) {
        guard let container = document.nodes[containerID] else {
            return (LayoutConstants.minNodeWidth, LayoutConstants.minNodeHeight)
        }
        let actualHeaderH = effectiveHeaderHeight(for: container, baseHeaderHeight: headerHeight)
        let headerRequiredWidth: CGFloat
        if container.isTextNote && container.shape == .rectangle {
            headerRequiredWidth = max(container.width, 160.0)
        } else {
            headerRequiredWidth = headerMinimumWidth(for: container)
        }

        if container.childIDs.isEmpty {
            return (max(headerRequiredWidth, container.isTextNote ? 160.0 : 140.0), max(actualHeaderH + padding * 2.0 + 30.0, 70.0))
        }

        var minX: CGFloat = .greatestFiniteMagnitude
        var minY: CGFloat = .greatestFiniteMagnitude
        var maxX: CGFloat = -.greatestFiniteMagnitude
        var maxY: CGFloat = -.greatestFiniteMagnitude

        for childID in container.childIDs {
            guard let child = document.nodes[childID] else { continue }
            minX = min(minX, child.x)
            minY = min(minY, child.y)
            maxX = max(maxX, child.x + child.width)
            maxY = max(maxY, child.y + child.height)
        }

        guard minX < maxX && minY < maxY else {
            return (max(headerRequiredWidth, container.isTextNote ? 160.0 : 140.0), max(actualHeaderH + 20.0, 70.0))
        }

        let contentWidth = (maxX - minX) + padding * 2.0
        let contentHeight = (maxY - minY) + padding * 2.0 + actualHeaderH

        return (max(contentWidth, headerRequiredWidth, container.isTextNote ? 160.0 : 140.0), max(contentHeight, actualHeaderH + 40.0))
    }

    /// Tight fit container bounds around all its child nodes exactly, understanding internal content size and header width
    public static func tightFitContainerBounds(
        containerID: UUID,
        padding: CGFloat = LayoutConstants.containerPadding,
        headerHeight: CGFloat = LayoutConstants.containerHeaderHeight,
        in document: inout DocumentModel
    ) {
        guard var container = document.nodes[containerID],
              !container.isCollapsed else { return }

        let actualHeaderH = effectiveHeaderHeight(for: container, baseHeaderHeight: headerHeight)
        let headerRequiredWidth: CGFloat
        if container.isTextNote && container.shape == .rectangle {
            headerRequiredWidth = max(container.width, 160.0)
        } else {
            headerRequiredWidth = headerMinimumWidth(for: container)
        }

        if container.childIDs.isEmpty {
            container.width = max(headerRequiredWidth, container.isTextNote ? 160.0 : 200.0)
            container.height = max(actualHeaderH + padding * 2.0 + 40.0, 100.0)
            document.nodes[containerID] = container
            return
        }

        var minX: CGFloat = .greatestFiniteMagnitude
        var minY: CGFloat = .greatestFiniteMagnitude
        var maxX: CGFloat = -.greatestFiniteMagnitude
        var maxY: CGFloat = -.greatestFiniteMagnitude

        for childID in container.childIDs {
            guard let child = document.nodes[childID] else { continue }
            minX = min(minX, child.x)
            minY = min(minY, child.y)
            maxX = max(maxX, child.effectiveRect.maxX)
            maxY = max(maxY, child.effectiveRect.maxY)
        }

        guard minX < maxX && minY < maxY else { return }

        let contentWidth = (maxX - minX) + padding * 2.0
        let contentHeight = (maxY - minY) + padding * 2.0 + actualHeaderH
        let finalWidth = max(contentWidth, headerRequiredWidth, container.isTextNote ? 160.0 : 180.0)
        let finalHeight = max(contentHeight, actualHeaderH + 40.0)

        let targetX = minX - padding
        let targetY = minY - padding - actualHeaderH

        container.x = targetX
        container.y = targetY
        container.width = finalWidth
        container.height = finalHeight

        document.nodes[containerID] = container

        if let grandParentID = container.parentID {
            refitContainerBounds(containerID: grandParentID, padding: padding, headerHeight: headerHeight, in: &document)
        }
    }

    /// Automatically organizes and balances internal layout of children inside the container
    public static func autoLayoutContainerChildren(
        containerID: UUID,
        spacing: CGFloat = 13.0,
        padding: CGFloat = LayoutConstants.containerPadding,
        headerHeight: CGFloat = LayoutConstants.containerHeaderHeight,
        columns: Int? = nil,
        in document: inout DocumentModel
    ) {
        guard let container = document.nodes[containerID],
              !container.childIDs.isEmpty,
              !container.isCollapsed else { return }

        // 1. First ensure any nested child containers are laid out bottom-up so their dimensions settle
        for childID in container.childIDs {
            if let child = document.nodes[childID], child.isContainer && !child.childIDs.isEmpty && !child.isCollapsed {
                autoLayoutContainerChildren(containerID: childID, spacing: spacing, padding: padding, headerHeight: headerHeight, columns: columns, in: &document)
            }
        }

        guard let freshContainer = document.nodes[containerID] else { return }
        let children = freshContainer.childIDs.compactMap { document.nodes[$0] }
        guard !children.isEmpty else { return }

        // Sort children in visual reading order (top-to-bottom, left-to-right)
        let sorted = children.sorted { a, b in
            if abs(a.y - b.y) > 20 {
                return a.y < b.y
            }
            return a.x < b.x
        }

        // Determine optimal columns (1-2 for small counts, 3-4 for larger)
        let count = sorted.count
        let cols = columns ?? (count <= 3 ? count : (count <= 6 ? 2 : (count <= 12 ? 3 : 4)))

        let actualHeaderH = effectiveHeaderHeight(for: freshContainer, baseHeaderHeight: headerHeight)

        let startX = freshContainer.x + padding
        let startY = freshContainer.y + actualHeaderH + padding

        var curX = startX
        var curY = startY
        var rowMaxH: CGFloat = 0
        var colIndex = 0

        for child in sorted {
            guard let freshChild = document.nodes[child.id] else { continue }
            let delta = CGPoint(x: curX - freshChild.x, y: curY - freshChild.y)
            if delta != .zero {
                // If child is a container with nested children, translate entire subtree in lockstep
                translateHierarchy(rootID: child.id, delta: delta, in: &document)
            }

            let currentH = document.nodes[child.id]?.height ?? freshChild.height
            let currentW = document.nodes[child.id]?.width ?? freshChild.width
            rowMaxH = max(rowMaxH, currentH)
            colIndex += 1

            if colIndex >= cols {
                colIndex = 0
                curX = startX
                curY += rowMaxH + spacing
                rowMaxH = 0
            } else {
                curX += currentW + spacing
            }
        }

        tightFitContainerBounds(containerID: containerID, padding: padding, headerHeight: headerHeight, in: &document)
    }

    /// Toggles collapse/expand of a container
    public static func toggleCollapse(
        containerID: UUID,
        in document: inout DocumentModel
    ) {
        guard var container = document.nodes[containerID], container.isContainer else { return }
        let before = document
        // The box and the boxes around it, with the room each takes now
        var grown: [(UUID, CGRect)] = [], next: UUID? = containerID
        while let id = next, let node = document.nodes[id], grown.count < 64 { grown.append((id, node.effectiveRect)); next = node.parentID }
        container.isCollapsed.toggle()
        document.nodes[containerID] = container

        if !container.isCollapsed {
            refitContainerBounds(containerID: containerID, in: &document)
            for (id, before) in grown {
                makeRoom(for: id, grownFrom: before, in: &document)
                if let parent = document.nodes[id]?.parentID { refitContainerBounds(containerID: parent, in: &document) }
            }
        }
        // Closing changes no line, so that closing and opening a box leaves the map as it was.
        guard !container.isCollapsed else { return }
        // Links of what is inside now end somewhere else, across changed ground: those that need it find a clear way
        let inside = allDescendantIDs(of: containerID, in: document)
        LinkRouter.settle(Set(document.linkOrder.filter { document.links[$0].map { inside.contains($0.sourceNodeID) || inside.contains($0.targetNodeID) } ?? false }), in: &document)
        LinkRouter.settle(since: before, in: &document)
    }

    /// Moves neighbours out of the way of a unit that grew to the right or downwards, and only if it now covers one.
    /// Everything that began right of the old rect moves right by the growth, everything that began below it moves
    /// down: the arrangement keeps its order, and units that did not overlap before cannot overlap afterwards.
    /// Returns whether anything moved.
    @discardableResult
    public static func makeRoom(for id: UUID, grownFrom old: CGRect, in document: inout DocumentModel) -> Bool {
        guard let node = document.nodes[id] else { return false }
        let new = node.effectiveRect, right = max(0, new.maxX - old.maxX), down = max(0, new.maxY - old.maxY)
        let siblings = document.nodeOrder.filter { $0 != id && document.nodes[$0]?.parentID == node.parentID }
        let covers = siblings.contains { sibling in
            let rect = document.nodes[sibling]!.effectiveRect
            return rect.intersects(new) && !rect.intersects(old)
        }
        guard covers else { return false }
        for sibling in siblings {
            let rect = document.nodes[sibling]!.effectiveRect
            let delta = CGPoint(x: rect.minX >= old.maxX ? right : 0, y: rect.minY >= old.maxY ? down : 0)
            if delta != .zero { translateHierarchy(rootID: sibling, delta: delta, in: &document) }
        }
        return true
    }

    /// Checks if a node is an ancestor of another node
    public static func isAncestor(
        potentialAncestorID: UUID,
        of targetID: UUID,
        in document: DocumentModel
    ) -> Bool {
        var current = document.nodes[targetID]
        var visited = Set<UUID>()
        while let parentID = current?.parentID {
            if parentID == potentialAncestorID { return true }
            if visited.contains(parentID) { break } // Cycle protection
            visited.insert(parentID)
            current = document.nodes[parentID]
        }
        return false
    }

    /// Collects all child IDs recursively
    public static func allDescendantIDs(
        of containerID: UUID,
        in document: DocumentModel
    ) -> Set<UUID> {
        var result = Set<UUID>()
        guard let container = document.nodes[containerID] else { return result }

        for childID in container.childIDs {
            result.insert(childID)
            result.formUnion(allDescendantIDs(of: childID, in: document))
        }
        return result
    }

    /// Returns true if this node or any of its ancestors is collapsed
    public static func isHidden(nodeID: UUID, in document: DocumentModel) -> Bool {
        var current = document.nodes[nodeID]
        var visited = Set<UUID>()
        while let parentID = current?.parentID {
            if visited.contains(parentID) { break }
            visited.insert(parentID)
            if let parent = document.nodes[parentID], parent.isCollapsed {
                return true
            }
            current = document.nodes[parentID]
        }
        return false
    }

    /// Resolves the nearest non-hidden ancestor (or self if not hidden): the outermost collapsed
    /// ancestor, which may sit above expanded containers in the chain.
    public static func visibleAncestor(for nodeID: UUID, in document: DocumentModel) -> UUID {
        var visibleID = nodeID
        var currentID = nodeID
        var visited = Set<UUID>()
        while let node = document.nodes[currentID], let parentID = node.parentID {
            if visited.contains(parentID) { break }
            visited.insert(parentID)
            guard let parent = document.nodes[parentID] else { break }
            if parent.isCollapsed {
                visibleID = parentID
            }
            currentID = parentID
        }
        return visibleID
    }

    /// Validates hierarchical containment tree invariants
    public static func validateTree(in document: DocumentModel) -> (isValid: Bool, error: String?) {
        for (nodeID, node) in document.nodes {
            // Check parentID validity
            if let pID = node.parentID {
                guard let parent = document.nodes[pID] else {
                    return (false, "Node \(node.label) (\(nodeID)) has dangling parentID \(pID)")
                }
                guard parent.childIDs.contains(nodeID) else {
                    return (false, "Node \(node.label) (\(nodeID)) parent \(pID) does not list it in childIDs")
                }
            }

            // Check childIDs validity
            var childSet = Set<UUID>()
            for cID in node.childIDs {
                if childSet.contains(cID) {
                    return (false, "Container \(node.label) (\(nodeID)) contains duplicate childID \(cID)")
                }
                childSet.insert(cID)
                guard let child = document.nodes[cID] else {
                    return (false, "Container \(node.label) (\(nodeID)) references dangling childID \(cID)")
                }
                guard child.parentID == nodeID else {
                    return (false, "Child \(child.label) (\(cID)) has parentID \(String(describing: child.parentID)), expected \(nodeID)")
                }
            }

            // Cycle detection
            var visited = Set<UUID>([nodeID])
            var cur = node
            while let pID = cur.parentID {
                if visited.contains(pID) {
                    return (false, "Containment cycle detected containing node \(nodeID) and parent \(pID)")
                }
                visited.insert(pID)
                guard let p = document.nodes[pID] else { break }
                cur = p
            }
        }
        return (true, nil)
    }
}

// MARK: - Font Levels & Nesting Hierarchy

/// Seven font levels: five you can pick (XS 10 ... XL 20) and two smaller ones (8, 6 pt) that only
/// nesting reaches, so a normal M top can hold 4 levels.
/// Dropping a node into a container steps its text down to at least one level below the container,
/// once, at the drop; dragging it out restores its own choice. Fonts are otherwise independent:
/// editing one node's font never changes another's.
/// (Tufts VUE draws each nested child at 75% of its parent, compounding with no floor or depth limit;
/// LiteVUE keeps VUE's "derive, never overwrite" rule but uses discrete levels, a floor and a depth cap
/// so every tier stays readable.)
public enum FontLevel {
    public static let count = 7
    /// Levels offered in the Inspector, menu and shortcuts (XS ... XL).
    public static let pickable: ClosedRange<Int> = 3...7
    /// Deepest nesting allowed below a top-level node (5 tiers in all).
    public static let maxNestingDepth = 4
    public static let names = ["3XS", "2XS", "XS", "S", "M", "L", "XL"]
    public static let defaultSizes: [CGFloat] = [6, 8, 10, 12, 14, 17, 20]
    /// Fine-tuning range inside each level. Bands do not overlap, so a parent's font always exceeds its child's.
    public static let bands: [ClosedRange<CGFloat>] = [6...7, 8...9, 10...11, 12...13, 14...16, 17...19, 20...28]
    public static let minimumSize: CGFloat = 6

    /// Level 1...7 for a font size. Sizes under 6 count as the smallest level, over 28 as XL.
    public static func level(for size: CGFloat) -> Int {
        if size < 8 { return 1 }
        if size < 10 { return 2 }
        if size < 12 { return 3 }
        if size < 14 { return 4 }
        if size < 17 { return 5 }
        if size < 20 { return 6 }
        return 7
    }

    public static func defaultSize(for level: Int) -> CGFloat {
        defaultSizes[min(max(level, 1), count) - 1]
    }

    public static func band(for level: Int) -> ClosedRange<CGFloat> {
        bands[min(max(level, 1), count) - 1]
    }

    public static func name(for level: Int) -> String {
        names[min(max(level, 1), count) - 1]
    }
}

extension ContainmentEngine {
    /// The font the user picked for a node.
    public static func chosenFontSize(of node: NodeModel) -> CGFloat {
        node.chosenFontSize ?? node.fontSize
    }

    /// Height of every subtree: a leaf is 0, a container of leaves is 1. Cycle-safe.
    public static func subtreeHeights(in document: DocumentModel) -> [UUID: Int] {
        var heights: [UUID: Int] = [:]
        var visiting = Set<UUID>()
        func height(_ id: UUID) -> Int {
            if let h = heights[id] { return h }
            guard let node = document.nodes[id], !visiting.contains(id) else { return 0 }
            visiting.insert(id)
            var h = 0
            for childID in node.childIDs where document.nodes[childID]?.parentID == id {
                h = max(h, height(childID) + 1)
            }
            visiting.remove(id)
            heights[id] = h
            return h
        }
        for id in document.nodes.keys { _ = height(id) }
        return heights
    }

    /// Number of ancestors above a node (top-level node = 0).
    public static func nestingDepth(of nodeID: UUID, in document: DocumentModel) -> Int {
        var depth = 0
        var visited = Set<UUID>([nodeID])
        var current = document.nodes[nodeID]
        while let parentID = current?.parentID, let parent = document.nodes[parentID], !visited.contains(parentID) {
            visited.insert(parentID)
            depth += 1
            current = parent
        }
        return depth
    }

    /// The font a node gets when it lands under `parentFont`: its own choice if that is already at
    /// least one level smaller, otherwise the level just below the parent (never under 6 pt).
    public static func nestedFontSize(chosen: CGFloat, parentFont: CGFloat?) -> CGFloat {
        guard let parentFont else { return chosen }
        let maxLevel = FontLevel.level(for: parentFont) - 1
        guard maxLevel >= 1 else { return FontLevel.minimumSize }
        return FontLevel.level(for: chosen) <= maxLevel ? chosen : FontLevel.defaultSize(for: maxLevel)
    }

    /// Applies the nesting step to a subtree that was just docked or undocked, and to nothing else.
    /// Fonts are independent afterwards: editing any node's font never changes another node.
    /// Each node's own choice (`chosenFontSize`) is kept, so dragging the subtree back out restores it.
    @discardableResult
    public static func applyNestingFonts(rootID: UUID, in document: inout DocumentModel) -> [UUID: (old: CGFloat, new: CGFloat)] {
        guard let root = document.nodes[rootID] else { return [:] }
        var changes: [UUID: (old: CGFloat, new: CGFloat)] = [:]
        var visited = Set<UUID>()
        func visit(_ id: UUID, parentFont: CGFloat?) {
            guard !visited.contains(id), var node = document.nodes[id] else { return }
            visited.insert(id)
            let chosen = chosenFontSize(of: node)
            node.chosenFontSize = chosen
            let size = nestedFontSize(chosen: chosen, parentFont: parentFont)
            if node.fontSize != size {
                changes[id] = (node.fontSize, size)
                node.fontSize = size
            }
            document.nodes[id] = node
            for childID in node.childIDs where document.nodes[childID]?.parentID == id {
                visit(childID, parentFont: size)
            }
        }
        visit(rootID, parentFont: root.parentID.flatMap { document.nodes[$0]?.fontSize })
        settleGeometry(afterFontChanges: changes, in: &document)
        return changes
    }

    /// After shown fonts change, restore geometry that depends on them: a container's header grows or
    /// shrinks with its font, so its children are re-seated below it; a text note grows to hold its
    /// wrapped text (never shrinks: boxes stay freely sized). Parents then grow to enclose.
    public static func settleGeometry(afterFontChanges changes: [UUID: (old: CGFloat, new: CGFloat)], in document: inout DocumentModel) {
        guard !changes.isEmpty else { return }
        var parentsToRefit = Set<UUID>()
        for id in changes.keys {
            guard var node = document.nodes[id] else { continue }
            if node.isTextNote && node.childIDs.isEmpty && !node.label.isEmpty {
                let needed = GeometryMath.textNoteContentHeight(for: node.label, fontSize: node.fontSize, width: node.width)
                if needed > node.height {
                    node.height = needed
                    document.nodes[id] = node
                }
            }
            if !node.childIDs.isEmpty && !node.isCollapsed {
                for childID in node.childIDs where document.nodes[childID]?.parentID == id {
                    ensureDomainEnclosure(childID: childID, in: &document)
                }
                parentsToRefit.insert(id)
            }
            if let parentID = node.parentID, document.nodes[parentID] != nil {
                parentsToRefit.insert(parentID)
            }
        }
        for id in parentsToRefit {
            refitContainerBounds(containerID: id, in: &document)
        }
    }

    /// Narrowest width at which a concept container's header shows its title on one line next to the
    /// icon, child-count badge and collapse button (they used to squeeze the title into "Conc / ept").
    public static func headerMinimumWidth(for container: NodeModel) -> CGFloat {
        guard !(container.isTextNote && container.shape == .rectangle) else { return 0 }
        let titleWidth = GeometryMath.boldTextLineWidth(container.label, fontSize: container.fontSize)
        let digits = CGFloat(String(max(container.childIDs.count, 1)).count)
        // 10 pad + 14 icon + 8 gap + title + 24 gap/spacer/gap + (10 + 6/digit) badge + 8 gap + 18 button + 10 pad + 2 rounding
        return ceil(titleWidth + 104.0 + 6.0 * digits)
    }

    /// True when every dragged subtree fits under `containerID` without exceeding the depth limit.
    public static func canNest(_ nodeIDs: [UUID], into containerID: UUID, in document: DocumentModel) -> Bool {
        let heights = subtreeHeights(in: document)
        let targetDepth = nestingDepth(of: containerID, in: document)
        for id in nodeIDs where id != containerID {
            if targetDepth + 1 + (heights[id] ?? 0) > FontLevel.maxNestingDepth { return false }
        }
        return true
    }

    /// Uniformly scales a subtree's geometry about the root's top-left corner (like VUE's child scale),
    /// so nothing inside overlaps. Boxes stay freely resizable afterwards.
    public static func scaleHierarchy(rootID: UUID, factor: CGFloat, in document: inout DocumentModel) {
        guard factor > 0, factor != 1, let root = document.nodes[rootID] else { return }
        let origin = CGPoint(x: root.x, y: root.y)
        var stack = [rootID]
        var visited = Set<UUID>()
        while let id = stack.popLast() {
            guard !visited.contains(id), var node = document.nodes[id] else { continue }
            visited.insert(id)
            node.x = origin.x + (node.x - origin.x) * factor
            node.y = origin.y + (node.y - origin.y) * factor
            node.width = max(LayoutConstants.minNodeWidth, node.width * factor)
            node.height = max(LayoutConstants.minNodeHeight, node.height * factor)
            if node.isTextNote && node.childIDs.isEmpty {
                // A note's height belongs to its wrapped text.
                node.height = max(LayoutConstants.minNodeHeight,
                                  GeometryMath.textNoteContentHeight(for: node.label, fontSize: node.fontSize, width: node.width))
            }
            document.nodes[id] = node
            stack.append(contentsOf: node.childIDs)
        }
    }

    /// Re-seats children below (possibly resized) headers and grows containers to enclose them, deepest first.
    public static func reseatHierarchy(rootID: UUID, in document: inout DocumentModel) {
        guard let root = document.nodes[rootID] else { return }
        for childID in root.childIDs where document.nodes[childID]?.parentID == rootID {
            reseatHierarchy(rootID: childID, in: &document)
        }
        for childID in root.childIDs where document.nodes[childID]?.parentID == rootID {
            ensureDomainEnclosure(childID: childID, in: &document)
        }
        refitContainerBounds(containerID: rootID, in: &document)
    }
}
