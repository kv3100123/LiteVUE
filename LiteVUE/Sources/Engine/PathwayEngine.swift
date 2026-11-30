import Foundation
import CoreGraphics

/// One stop on a presentation walkthrough, resolved against the document as it is now.
public struct PresentationStep: Identifiable, Equatable, Sendable {
    public let id: UUID
    /// The node on screen for this step: the entry's node, or the collapsed container hiding it.
    public let nodeID: UUID
    public let title: String
    public let notes: String
    /// Displayed nodes linked to `nodeID`, framed with it so the relationships stay in view.
    public let neighborIDs: Set<UUID>
}

/// Where the presentation camera looks. Separate from the canvas zoom and pan, so presenting
/// leaves the editing viewport exactly as it was.
public struct PresentationCamera: Equatable, Sendable {
    public var scale: CGFloat
    public var offset: CGPoint

    public init(scale: CGFloat, offset: CGPoint) {
        self.scale = scale
        self.offset = offset
    }
}

public struct PathwayEngine {
    public static let maxCameraScale: CGFloat = 2.0
    /// Neighbors are dropped from the frame if including them would shrink the map below this.
    public static let minNeighborFramingScale: CGFloat = 0.5
    public static let dimmedNodeOpacity: CGFloat = 0.18
    public static let neighborNodeOpacity: CGFloat = 0.8
    public static let dimmedLinkOpacity: CGFloat = 0.12

    /// The pathway being authored and presented: the chosen one, else the first.
    public static func activePathway(in document: DocumentModel) -> PathwayModel? {
        if let id = document.activePathwayID, let chosen = document.pathways.first(where: { $0.id == id }) {
            return chosen
        }
        return document.pathways.first
    }

    /// Steps of the active pathway, or every visible node in reading order if it has none.
    public static func steps(in document: DocumentModel) -> [PresentationStep] {
        if let pathway = activePathway(in: document) {
            let authored = pathway.entries.compactMap { entry -> PresentationStep? in
                guard let node = document.nodes[entry.nodeID] else { return nil }
                return makeStep(id: entry.id, node: node, label: entry.label, notes: entry.notes, in: document)
            }
            if !authored.isEmpty {
                return authored
            }
        }

        return document.nodes.values
            .filter { !ContainmentEngine.isHidden(nodeID: $0.id, in: document) }
            .sorted { a, b in
                if abs(a.y - b.y) > 20 { return a.y < b.y }
                if a.x != b.x { return a.x < b.x }
                return a.id.uuidString < b.id.uuidString
            }
            .map { makeStep(id: $0.id, node: $0, label: "", notes: "", in: document) }
    }

    private static func makeStep(id: UUID, node: NodeModel, label: String, notes: String, in document: DocumentModel) -> PresentationStep {
        let lines = node.label
            .components(separatedBy: "\n")
            .map { $0.strippedFormattingPrefix.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let bodyText = lines.dropFirst().joined(separator: "\n")
        let displayedID = ContainmentEngine.visibleAncestor(for: node.id, in: document)

        var neighbors = Set<UUID>()
        for link in document.links.values {
            let source = ContainmentEngine.visibleAncestor(for: link.sourceNodeID, in: document)
            let target = ContainmentEngine.visibleAncestor(for: link.targetNodeID, in: document)
            guard source != target else { continue }
            if source == displayedID { neighbors.insert(target) }
            if target == displayedID { neighbors.insert(source) }
        }

        return PresentationStep(
            id: id,
            nodeID: displayedID,
            title: label.isEmpty ? (lines.first ?? "") : label,
            notes: [notes, node.notes, bodyText].first { !$0.isEmpty } ?? "",
            neighborIDs: neighbors
        )
    }

    /// Fits `rect` into the part of the viewport left clear of the caption and controls.
    public static func camera(framing rect: CGRect, viewport: CGSize, bottomInset: CGFloat = 170.0) -> PresentationCamera {
        let horizontalInset: CGFloat = 60.0
        let topInset: CGFloat = 50.0
        let availableWidth = viewport.width - horizontalInset * 2.0
        let availableHeight = viewport.height - topInset - bottomInset
        guard availableWidth > 0, availableHeight > 0, rect.width > 0, rect.height > 0 else {
            return PresentationCamera(scale: 1.0, offset: .zero)
        }

        let scale = max(0.05, min(availableWidth / rect.width, availableHeight / rect.height, maxCameraScale))
        return PresentationCamera(
            scale: scale,
            offset: CGPoint(
                x: horizontalInset + availableWidth / 2.0 - rect.midX * scale,
                y: topInset + availableHeight / 2.0 - rect.midY * scale
            )
        )
    }

    /// Frames a step with its neighbors, or alone when they are too far away to share the view.
    public static func camera(for step: PresentationStep, in document: DocumentModel, viewport: CGSize) -> PresentationCamera {
        guard let focus = document.nodes[step.nodeID]?.effectiveRect else {
            return PresentationCamera(scale: 1.0, offset: .zero)
        }
        let withNeighbors = step.neighborIDs
            .compactMap { document.nodes[$0]?.effectiveRect }
            .reduce(focus) { $0.union($1) }
        let wide = camera(framing: withNeighbors, viewport: viewport)
        return wide.scale >= minNeighborFramingScale ? wide : camera(framing: focus, viewport: viewport)
    }

    /// The whole visible map, for the overview.
    public static func overviewCamera(in document: DocumentModel, viewport: CGSize) -> PresentationCamera {
        let visible = document.nodes.values
            .filter { !ContainmentEngine.isHidden(nodeID: $0.id, in: document) }
            .map(\.effectiveRect)
        guard let first = visible.first else {
            return PresentationCamera(scale: 1.0, offset: .zero)
        }
        return camera(framing: visible.reduce(first) { $0.union($1) }, viewport: viewport)
    }

    /// The step's node with everything inside it and around it, which should not be dimmed.
    private static func focusGroup(of step: PresentationStep, in document: DocumentModel) -> Set<UUID> {
        var group = ContainmentEngine.allDescendantIDs(of: step.nodeID, in: document)
        group.insert(step.nodeID)
        return group
    }

    public static func nodeOpacity(of nodeID: UUID, during step: PresentationStep, in document: DocumentModel) -> CGFloat {
        if focusGroup(of: step, in: document).contains(nodeID) ||
           ContainmentEngine.isAncestor(potentialAncestorID: nodeID, of: step.nodeID, in: document) {
            return 1.0
        }
        return step.neighborIDs.contains(nodeID) ? neighborNodeOpacity : dimmedNodeOpacity
    }

    public static func linkOpacity(sourceID: UUID, targetID: UUID, during step: PresentationStep, in document: DocumentModel) -> CGFloat {
        let group = focusGroup(of: step, in: document)
        return group.contains(sourceID) || group.contains(targetID) ? 1.0 : dimmedLinkOpacity
    }
}
